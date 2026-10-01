// Three gates, one question: the console, the rules and the API.
//
// ── WHAT THIS IS FOR ───────────────────────────────────────────────────
//
// Every button on the procurement desk and the Sheets console ends at
// POST /admin/gateway, which checks a permission key. Three things can
// disagree about that key, and each disagreement has its own failure:
//
//   • The console offers what the API refuses. The staffer presses
//     "Payment received", watches "Telling the vendor to issue…" sit on
//     screen for twenty seconds, gets a 403, and cannot tell whether
//     the supplier was told or not. A button that can only refuse is
//     worse than no button: it teaches people the tool is broken.
//
//   • The API refuses what the rules allow. An account ticked for
//     `sheets.sync` — which is exactly what the permission catalogue
//     sells as "Run syncs" — pressed Sync now, got a 403, and fell
//     through to the LEGACY browser importer, which works only on a
//     link-shared sheet. A sheet of customer names and phone numbers is
//     the one thing that must never be link-shared.
//
//   • A route takes a spreadsheet id from the client. readLeadsSheet
//     forwarded whatever `sheetId` it was handed and the Gateway opened
//     it with the company Google account: up to 5,000 rows of ANY sheet
//     that account can see — a supplier's confidential rates, the
//     Confirmed Booking Data register, Central Leads.
//
// Static, like voucherperm.test.mjs: the languages that describe one
// decision, read side by side. It cannot prove the rules engine agrees
// (rules.test.mjs does that against the emulator); it proves that
// nobody moved one side of the decision without the other.
import { readFileSync } from 'node:fs';

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const read = (p) => readFileSync(`${ROOT}/${p}`, 'utf8');
const APP = read('server/app.js');
const RULES = read('firestore.rules');
const PERMS = read('lib/data/models/permissions.dart');
const DESK = read('lib/features/admin/admin_hotel_desk.dart');
const SHEETS = read('lib/features/admin/admin_sheets.dart');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

console.log('\n1. the gateway gate reads `enabled` the way everyone else does');

{
  // StaffMember.fromMap defaults `enabled` to false and firestore.rules
  // requires `enabled == true`. This gate said `!== false`, so a staff
  // document written WITHOUT the field — an import, a script, a hand
  // edit in the Firebase console — showed as disabled on the Staff
  // screen, was refused by every rule, and still passed here.
  check('the gate requires enabled === true',
    /staff\.enabled === true/.test(APP));
  check('nothing still asks the looser question',
    !/staff\.enabled !== false/.test(APP),
    'one `!== false` left is one door still open');
  check('firestore.rules asks the same',
    /enabled == true/.test(RULES));
  const STAFF = read('lib/data/models/cms_models.dart');
  const fromMap = STAFF.slice(STAFF.indexOf('factory StaffMember.fromMap'),
    STAFF.indexOf('factory StaffMember.fromMap') + 900);
  check('StaffMember defaults a missing `enabled` to false',
    /enabled: m\['enabled'\] as bool\? \?\? false/.test(fromMap),
    'the console said disabled, the rules said no, the API said yes');
}

console.log('\n2. a sync is reachable by everyone the rules allow');

{
  const sheetKeys = ['crm.edit', 'sheets.sync', 'sheets.manage'];
  check('the API accepts all three on syncLeadSheet/readLeadsSheet',
    /sheetActions = \["syncLeadSheet", "readLeadsSheet"\]/.test(APP) &&
    sheetKeys.every((k) =>
      new RegExp(`holds\\([^)]*"${k.replace('.', '\\.')}"`).test(APP)));
  check('firestore.rules accepts the same three on a connection',
    sheetKeys.every((k) =>
      new RegExp(`hasPerm\\('${k.replace('.', '\\.')}'\\)`).test(RULES)));
  check('the catalogue really sells sheets.sync as a thing to hold',
    /'sheets\.sync': 'sheets\.view'/.test(PERMS));
  check('the Sheets console gates Sync on the same three, not on one',
    sheetKeys.every((k) =>
      new RegExp(`_canSync[\\s\\S]{0,400}?'${k.replace('.', '\\.')}'`)
        .test(SHEETS) ||
      new RegExp(`'${k.replace('.', '\\.')}'[\\s\\S]{0,400}?_canSync`)
        .test(SHEETS)),
    'the screen that offers the button decides who sees it');
  check('connecting and disconnecting a sheet stays on sheets.manage',
    /_canManage =>[\s\S]{0,160}?'sheets\.manage'/.test(SHEETS) &&
    /allow create, delete: if hasPerm\('sheets\.manage'\)/.test(RULES));
}

console.log('\n3. readLeadsSheet opens a REGISTERED sheet, not any sheet');

{
  check('the action resolves its sheet from sheetConnections',
    /action === "readLeadsSheet"[\s\S]{0,900}?collection\("sheetConnections"\)/
      .test(APP));
  check('an unregistered id is refused, not forwarded',
    /not a registered lead connection/.test(APP));
  check('the sheet id sent on is the STORED one',
    /params\.sheetId = String\(c\.sheetId \|\| ""\)/.test(APP),
    'reading it back from the client is the hole, not the fix');
  // `params` is a const binding. The first cut of this branch did
  // `params = { ...params, ... }`, which throws TypeError the moment
  // readLeadsSheet is called at all — a gate that refuses everyone,
  // including the five-minute importer.
  check('it mutates params rather than rebinding a const',
    /const \{ action, \.\.\.params \} = req\.body/.test(APP) &&
    !/\n\s*params = \{/.test(APP));
  // A LEGACY vendor's own quote sheet is read through THIS action:
  // admin_hotel_desk's quote pull and the vendor diagnostics both call
  // SheetsSyncService.fetchRows with an ad-hoc SheetConnection built
  // from the vendor record, and that id lives in hotelVendors. Refuse
  // it and fetchRows falls through to the public CSV export, which
  // 404s on a private sheet — and the desk tells the operator to share
  // a sheet of supplier pricing as "Anyone with the link".
  check('a vendor quote sheet is still readable, on procurement.manage',
    /vendorHoldingSheet\(db, wanted\)/.test(APP) &&
    /holdsPerm\("procurement\.manage"\)/.test(APP));
  check('the desk really does read a vendor sheet through fetchRows',
    /sheets\.fetchRows\(SheetConnection\(/.test(DESK) &&
    /action': 'readLeadsSheet'/.test(
      read('lib/data/sheets/sheets_sync.dart')),
    'if this stops being true the vendor branch can go');
  check('and the permission is answerable at that point',
    /let holdsPerm = \(\) => allowed;/.test(APP) &&
    /holdsPerm = holds;/.test(APP));
}

console.log('\n4. the desk offers only what the API will do');

{
  // Every one of these ends at /admin/gateway. crmActions → crm.edit;
  // everything else → procurement.manage.
  const crmActions = APP.slice(APP.indexOf('const crmActions'),
    APP.indexOf('const crmActions') + 400);
  check('the booking register is a CRM action server-side',
    /createBookingSheet/.test(crmActions) &&
    /refreshBookingSheet/.test(crmActions));
  check('so the Booking Data button asks for crm.edit',
    /canReach\(ref, 'crm\.edit'\)[\s\S]{0,300}?Booking Data/.test(DESK));
  check('Central Leads still asks the same',
    /'crm\.edit'\)[\s\S]{0,300}?Central Leads/.test(DESK));
  check('Diagnostics asks for procurement.manage',
    /canReach\(ref, 'procurement\.manage'\)[\s\S]{0,400}?Diagnostics/
      .test(DESK),
    'it runs testGateway + listVendorSheets + the allow-list audit');
  check('Need booking and Payment received ask for procurement.manage',
    /_can\('procurement\.manage'\)[\s\S]{0,400}?Need booking/.test(DESK) &&
    /_can\('procurement\.manage'\)[\s\S]{0,700}?Payment received/.test(DESK));
  check('emailing a quotation asks for it too',
    /_can\('procurement\.manage'\)[\s\S]{0,900}?'action': 'emailQuote'/
      .test(DESK),
    'emailQuote sends from the company Google account');
}

console.log('\n5. the vendor Gateway panel is one decision, said once');

{
  const dlg = DESK.slice(DESK.indexOf('class _VendorDialogState'));
  check('the panel has a single permission getter',
    /_canUseGateway => canReach\(ref, 'procurement\.manage'\)/.test(dlg));
  const wired = (dlg.match(/_gwBusy \|\| !_canUseGateway \? null :/g) || [])
    .length;
  const bare = (dlg.match(/onPressed: _gwBusy \? null :/g) || []).length;
  check('every Gateway button is wired to it', wired >= 10 && bare === 0,
    `wired=${wired} ungated=${bare}`);
  check('the WhatsApp OTP pair is wired too — same door',
    (dlg.match(/_otpBusy \|\| !_canUseGateway \? null :/g) || []).length === 2);
  check('and the reason is stated rather than left to be guessed',
    /Procurement · Manage permission/.test(dlg),
    'ten greyed buttons and no sentence is a screen that looks broken');
}

console.log('\n6. an outcome always reaches the operator');

{
  // finish() is the ONLY way a job's result is recorded. Swallowed, the
  // job reads "running" for ever and the console tells the operator it
  // "has NOT failed: check again shortly, do not re-click" — about a
  // vendor sheet that may or may not have been created.
  check('the job write is retried, not swallowed',
    /for \(let attempt = 1; attempt <= 3; attempt\+\+\)[\s\S]{0,400}?jobRef\.set/
      .test(APP));
  check('a final failure is logged with the action and job id',
    /gateway job outcome not recorded/.test(APP));
  check('rotateToken says WHICH end moved when the store fails',
    /the Gateway now holds the NEW token/.test(APP),
    'otherwise the two ends part and the repair button cannot authenticate');
  // The retry above is worthless against a value Firestore will NEVER
  // accept. A sheet read answers with `rows: [[…], […]]`, and an array
  // inside an array is rejected every time — so the outcome is made
  // storable before it is stored.
  check('the outcome is made storable before it is stored',
    /const firestoreSafe = \(v\) =>/.test(APP) &&
    /v\.some\(\(x\) => Array\.isArray\(x\)\)/.test(APP));
  check('an answer too large to record says so instead of vanishing',
    /MAX_RESULT_BYTES/.test(APP) &&
    /too large to record as a job result/.test(APP));
  check('and the client decodes the rows it gets back',
    /rows is String/.test(read('lib/data/sheets/sheets_sync.dart')) &&
    /json\.decode\(rows\)/.test(read('lib/data/sheets/sheets_sync.dart')),
    'a server that encodes and a client that does not is the same bug twice');
}

console.log('\n7. an address is an identity only once it is proven — at every gate');

{
  // firestore.rules requires email_verified == true for staff and
  // customers. The server decodes the same token in two places —
  // requireStaff and /admin/gateway — and neither asked. Closing the
  // rules alone would have left the API open to the identical token.
  const sites = (APP.match(/const decoded = await auth\.verifyIdToken\(idToken\);/g) || []).length;
  const asks = (APP.match(/verified = decoded\.email_verified === true;/g) || []).length;
  check('every token-decoding site reads email_verified',
    sites >= 2 && asks === sites, `decode sites=${sites}, asking=${asks}`);
  check('and refuses when it is not true',
    (APP.match(/email not verified — sign in with Google/g) || []).length === sites);
  check('the rules ask the same, through one helper',
    /function verifiedEmail\(\)/.test(RULES) &&
    /request\.auth\.token\.email_verified == true/.test(RULES));
}

console.log(`\n  ${pass} passed, ${fail} failed`);
if (fail) process.exit(1);
