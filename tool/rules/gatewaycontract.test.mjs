// Every action the API will accept has somewhere to go.
//
// ── WHAT THIS IS FOR ───────────────────────────────────────────────────
//
// POST /admin/gateway accepts exactly the actions in
// ADMIN_GATEWAY_ACTIONS. An action in that list reaches ONE of three
// places:
//
//   1. NON_GATEWAY_ACTIONS — done by this server, never forwarded (the
//      WhatsApp template checks, the vendor OTP pair, emailQuote).
//   2. Its own branch in the route — `if (action === "syncLeadSheet")`
//      and friends, which run their own module and return.
//   3. The Apps Script, as a `case "x":` in doPost's dispatch.
//
// An action in the list and in NONE of the three is accepted by the
// API, allowed past the permission gate, given a job id, answered 202
// — and then forwarded to a Gateway that replies "unsupported action".
// The operator watches a spinner, gets a failure with a message about
// the Apps Script, and the cause is a one-line edit to an array here.
// Nothing caught that, because the allow-list and the dispatch are in
// two languages in two files that are deployed separately: the Gateway
// is pasted into script.google.com BY HAND.
//
// The reverse is looser on purpose: the Apps Script implements actions
// this route never sends, because functions/request-fanout.js,
// vendor-pull.js and booking-mirror.js post to a Gateway directly
// (appendRequest, readQuotes, upsertBooking…). Those are checked here
// too, from the files that actually send them, rather than assumed.
//
// There are TWO deployed scripts, and the first cut of this file only
// knew about one — it reported `archive` as unimplemented when
// mavensfly-sheet-endpoint.gs has handled it all along. So the
// background check reads BOTH, and both dispatch styles: the Gateway
// switches on `case "x":`, the sheet endpoint tests
// `String(payload.action || "") === "x"`. It asks the question that
// actually matters — is this action implemented ANYWHERE — rather than
// guessing statically which of two settings fields an endpoint
// argument will hold at runtime.
import { readFileSync } from 'node:fs';

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const read = (p) => readFileSync(`${ROOT}/${p}`, 'utf8');
const APP = read('server/app.js');
const GS = read('tool/sheets/mavensfly-gateway.gs');
const APP_FANOUT = () => read('functions/request-fanout.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

/** The string entries of a `const NAME = [ … ];` array literal. */
const listOf = (src, name) => {
  // `const` in Node, `var` in the Apps Script.
  const at = src.search(new RegExp(`(?:const|var) ${name} = \\[`));
  if (at < 0) return null;
  const end = src.indexOf('];', at);
  return [...src.slice(at, end).matchAll(/"([A-Za-z][A-Za-z0-9_]*)"/g)]
    .map((m) => m[1]);
};

const allowed = listOf(APP, 'ADMIN_GATEWAY_ACTIONS');
const serverOnly = listOf(APP, 'NON_GATEWAY_ACTIONS');
const QUOTATION = listOf(read('functions/quotation-channel.js'),
  'QUOTATION_GATEWAY_ACTIONS') || [];
const implemented = [...GS.matchAll(/case "([A-Za-z][A-Za-z0-9_]*)":/g)]
  .map((m) => m[1]);

console.log('\n1. the three lists are readable at all');

check('ADMIN_GATEWAY_ACTIONS parsed', Array.isArray(allowed) && allowed.length > 10,
  `${allowed && allowed.length}`);
check('NON_GATEWAY_ACTIONS parsed', Array.isArray(serverOnly) && serverOnly.length > 0,
  `${serverOnly && serverOnly.length}`);
check('the Apps Script dispatch parsed', implemented.length > 10,
  `${implemented.length}`);

console.log('\n2. every accepted action has somewhere to go');

{
  // An action answered by a branch of the route itself. Matched on the
  // literal the route is written with, so renaming the action without
  // renaming the branch fails here rather than in production.
  const ownBranch = (a) =>
    new RegExp(`action === "${a}"`).test(APP);

  // Quotation actions go to the quotation engine (native or sheet web
  // app), a different upstream from the vendor Gateway.
  const viaQuotation = (a) => QUOTATION.includes(a) &&
    /if \(QUOTATION_GATEWAY_ACTIONS\.includes\(String\(action\)\)\) \{/.test(APP);

  const homeless = allowed.filter((a) =>
    !serverOnly.includes(a) &&
    !viaQuotation(a) &&
    !ownBranch(a) &&
    !implemented.includes(a));

  check('no accepted action is unroutable', homeless.length === 0,
    homeless.length
      ? `${homeless.join(', ')} — accepted by the API, handled by nobody, ` +
        'forwarded to a Gateway that will answer "unsupported action"'
      : '');

  // Said out loud so the numbers are in the log when one of them moves.
  const viaBranch = allowed.filter((a) =>
    !serverOnly.includes(a) && ownBranch(a));
  const viaScript = allowed.filter((a) =>
    !serverOnly.includes(a) && !ownBranch(a) && implemented.includes(a));
  console.log(`        ${allowed.length} accepted = ${serverOnly.length} ` +
    `server-only + ${viaBranch.length} own branch + ${viaScript.length} Apps Script`);
}

console.log('\n3. a server-only action is never ALSO forwarded');

{
  // NON_GATEWAY_ACTIONS is what lets the route run without a Gateway
  // URL configured. An action listed there that also has a `case` in
  // the Apps Script is two implementations of one thing, and which one
  // runs depends on a config field nobody associates with it.
  const both = serverOnly.filter((a) => implemented.includes(a));
  check('nothing is implemented in both places', both.length === 0,
    both.join(', '));
}

console.log('\n4. what the BACKGROUND senders ask for, the Gateway has');

{
  // These never touch /admin/gateway: the fan-out, the quote pull and
  // the booking mirror post to the Gateway themselves. They are the
  // paths that run with nobody watching, so a missing case here is a
  // delivery that fails at 3am.
  const senders = [
    'functions/request-fanout.js',
    'functions/vendor-pull.js',
    'functions/booking-mirror.js',
    'functions/central-leads.js',
    'server/sheets-import.js',
  ];
  const asked = new Set();
  for (const f of senders) {
    for (const m of read(f).matchAll(/action:\s*"([A-Za-z][A-Za-z0-9_]*)"/g)) {
      asked.add(m[1]);
    }
  }
  // Both scripts, both dispatch styles. `archive` lives in the sheet
  // endpoint behind an `if`, not in the Gateway behind a `case`.
  const ENDPOINT = read('tool/sheets/mavensfly-sheet-endpoint.gs');
  const handledAnywhere = new Set([
    ...implemented,
    ...[...ENDPOINT.matchAll(/case "([A-Za-z][A-Za-z0-9_]*)":/g)].map((m) => m[1]),
    ...[...ENDPOINT.matchAll(/action \|\| ""\) === "([A-Za-z][A-Za-z0-9_]*)"/g)]
      .map((m) => m[1]),
    ...[...GS.matchAll(/action \|\| ""\) === "([A-Za-z][A-Za-z0-9_]*)"/g)]
      .map((m) => m[1]),
  ]);
  const missing = [...asked].filter((a) =>
    !handledAnywhere.has(a) && !serverOnly.includes(a));
  check('every action a background sender posts is implemented somewhere',
    missing.length === 0,
    missing.length
      ? `${missing.join(', ')} — posted with nobody watching, handled by ` +
        'neither deployed script'
      : '');
  console.log(`        ${asked.size} action(s) posted directly; ` +
    `${handledAnywhere.size} implemented across both scripts`);
}

console.log('\n5. the version the server expects is the version served');

{
  // The Gateway is pasted in by hand. The one number that says which
  // paste is live has to be the one the doGet log claims.
  const served = /version:\s*(\d+)/.exec(GS);
  check('the Apps Script declares a version', !!served, 'no `version: N` found');
  if (served) console.log(`        Gateway serves version ${served[1]}`);
}

console.log('\n6. a write never overlaps a write');

{
  // Two executions could paint the same tab at once — the first
  // delivery after a format change migrates it, that outlives the
  // caller's wait, and the caller's retry started a second repaint on
  // top of the first. doPost takes the script lock for every action
  // that is not a pure read, and answers "busy" (transient) past its
  // wait so the caller retries instead of guessing.
  const readOnly = listOf(GS, 'READ_ONLY_ACTIONS');
  check('READ_ONLY_ACTIONS parsed', Array.isArray(readOnly) && readOnly.length > 3,
    `${readOnly && readOnly.length}`);
  const doPost = GS.slice(GS.indexOf('function doPost('),
    GS.indexOf('function dispatch_('));
  check('doPost takes the lock and always releases it',
    /LockService\.getScriptLock\(\)/.test(doPost) &&
    /tryLock\(LOCK_WAIT_MS\)/.test(doPost) &&
    /finally \{\s*if \(lock\) lock\.releaseLock\(\);/.test(doPost));
  check('a held lock is answered "busy", and marked transient',
    /error: "busy", transient: true/.test(doPost));
  const writers = ['appendRequest', 'appendCentralLead', 'upsertBooking',
    'syncVendorTabs', 'markPulled', 'markBookingPulled', 'setRequestStatus',
    'createVendorSheet', 'rotateToken', 'updateCentralLeads',
    'refreshBookingSheet', 'allowSheet'];
  const leaked = writers.filter((a) => readOnly.includes(a));
  check('nothing that writes is listed as read-only', leaked.length === 0,
    leaked.join(', '));
  check('readRequest waits for the writer it is checking on',
    !readOnly.includes('readRequest'),
    'a read during a repaint answers found:false for a row that is about to exist');
  const unknown = readOnly.filter((a) => !implemented.includes(a));
  check('every read-only action is a real action', unknown.length === 0,
    unknown.join(', '));
  check('the caller retries a busy Gateway',
    /last\.parsed\.transient === true/.test(APP_FANOUT()));
  check('and gives a delivery long enough to wait its turn',
    /appendRequest: \{ timeoutMs: 30000, retries: 3 \}/.test(APP_FANOUT()) &&
    /readRequest: \{ timeoutMs: 30000, retries: 3 \}/.test(APP_FANOUT()));
  // A phone number typed as "03001234567" was stored as the number
  // 3001234567 on both registers.
  const leads = GS.slice(GS.indexOf('function centralLeadsTab_('),
    GS.indexOf('function createCentralLeadsSheet_('));
  const book = GS.slice(GS.indexOf('function bookingTab_('),
    GS.indexOf('function bookingsTab_('));
  check('both registers keep Phone as text',
    /keepAsText_\(sheet, headers, \["Phone"\]\)/.test(leads) &&
    /keepAsText_\(sheet, headers, \["Phone"\]\)/.test(book) &&
    /setNumberFormat\("@"\)/.test(GS));
}

console.log(`\n  ${pass} passed, ${fail} failed`);
if (fail) process.exit(1);
