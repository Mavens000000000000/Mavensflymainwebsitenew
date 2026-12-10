// A failed sync must never switch a supplier off.
//
// ── THE LIVE DEFECT ────────────────────────────────────────────────────
//
// "Active vendor" was ON and saved — the vendor counter went 1 → 2.
// Sync tabs then failed. On reopening the record, Active was OFF again.
// Nobody toggled it. Same on a second vendor. That is the mechanism
// behind the original "Vendor mapping: 1 enabled vendor" symptom: a real
// supplier silently left every fan-out, and the only evidence was a
// counter inside a diagnostics dialog.
//
// ── WHAT WAS ACTUALLY WRONG ────────────────────────────────────────────
//
// Not the sync. `_enabled` was seeded once when the dialog opened and
// written back on EVERY save. A dialog opened against a snapshot taken
// before the vendor was activated re-asserted the old value the next
// time anything was saved. The sync failure was a coincidence of timing,
// not the cause — which is why looking for the code that "turns the
// vendor off on error" found nothing: there is none, and there never
// was.
//
// Two separate fixes follow from that:
//   - `enabled` is written only when a human moved the switch, so a
//     stale dialog is structurally incapable of changing it;
//   - sync outcomes are recorded as HEALTH (`syncHealthy`,
//     `lastSyncError`), which is a different fact from activity.
import { readFileSync } from 'node:fs';

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const DESK = readFileSync(
  `${ROOT}/lib/features/admin/admin_hotel_desk.dart`, 'utf8');
const MODEL = readFileSync(`${ROOT}/lib/data/models/vendor.dart`, 'utf8');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

console.log('\nvendor health — active is a human decision');

check('the dialog tracks whether a HUMAN moved the switch',
  /bool _enabledTouched = false;/.test(DESK));
check('moving the switch records that',
  /_enabledTouched = true;/.test(DESK));
check('an untouched switch is NOT written back on save',
  /if \(widget\.existing != null && !_enabledTouched\) \{\s*\n?\s*doc\.remove\('enabled'\);/
    .test(DESK),
  'a save still re-asserts a stale enabled value');
{
  // A NEW vendor has no prior value to preserve, so it must still be
  // written — otherwise every vendor is created without the flag.
  // 1200, not 600: the double-press guard added between the map build
  // and the save is part of the same block this asserts on.
  const save = /final doc = vendor\.toMap\(\);[\s\S]{0,1200}?saveDoc\(/.exec(DESK);
  check('a NEW vendor still writes enabled',
    save && /widget\.existing != null/.test(save[0]),
    'the removal must be conditional on editing an existing vendor');
}

console.log('\nvendor health — a sync failure records health, not activity');

{
  // `_syncTabs` grew a {force} parameter for "Repair formatting" — match
  // any signature so a parameter change breaks a CHECK, not the suite.
  const sync =
    /Future<void> _syncTabs\([^)]*\) async \{[\s\S]*?\n  \}/.exec(DESK)?.[0] ??
    '';
  check('_syncTabs exists', sync.length > 0);
  check('the failure path writes a health record',
    /_rememberVerify\(false,/.test(sync));
  check('and never touches enabled',
    !/'enabled'/.test(sync) && !/_enabled\b/.test(sync),
    'the sync path can reach the activity flag');
  check('the operator sees the verbatim error',
    /Sync failed: \$msg/.test(sync));
}
{
  const remember =
    /Future<void> _rememberVerify\([\s\S]*?\n  \}/.exec(DESK)[0];
  check('health is stored as syncHealthy', /'syncHealthy': ok/.test(remember));
  check('with the error text', /'lastSyncError'/.test(remember));
  check('and a timestamp', /'lastTabSyncAt'/.test(remember));
  check('it writes NOTHING else about the vendor',
    !/'enabled'/.test(remember) && !/'includeInFanout'/.test(remember),
    'a health write must not carry commercial fields');
  check('and merges rather than overwriting the record',
    /SetOptions\(merge: true\)/.test(remember));
}

console.log('\nvendor health — an unhealthy vendor stays visible');

check('the model carries syncHealthy', /final bool syncHealthy;/.test(MODEL));
check('the model carries lastSyncError',
  /final String lastSyncError;/.test(MODEL));
check('an older record with no health field reads as HEALTHY',
  /syncHealthy: m\['syncHealthy'\] as bool\? \?\? true/.test(MODEL),
  'defaulting to false would paint every existing supplier red');
check('the list shows a red badge rather than hiding the vendor',
  /SYNC FAILING/.test(DESK));
check('the badge carries the error text',
  /message: v\.lastSyncError\.isEmpty/.test(DESK));
// The vendor must still be listed and still receive requests — the
// badge is information, not a filter.
check('the badge is not used to filter the vendor out of any list',
  !/where\(\(v\) => v\.syncHealthy\)/.test(DESK) &&
  !/syncHealthy == true\)/.test(DESK));

console.log('\nvendor health — the two sync clocks are different facts');

check('the model separates the pull clock from the tab-sync clock',
  /final DateTime\? lastTabSyncAt;/.test(MODEL));
check('the list shows both, labelled',
  /pull \$\{_dt\(v\.lastSyncAt\)\}/.test(DESK) &&
  /tabs \$\{_dt\(v\.lastTabSyncAt\)\}/.test(DESK),
  'a vendor whose tabs had just been synced still read "—"');

console.log('\nD4 — a gateway button says what it is doing, immediately');

check('there is a named in-progress state', /String _gwOperation = ''/.test(DESK));
check('it is set by every gateway handler',
  (DESK.match(/_gwBegin\('[A-Z]/g) || []).length >= 5,
  `${(DESK.match(/_gwBegin\('[A-Z]/g) || []).length} handlers`);
check('the in-progress line renders while busy',
  /_gwBusy\s*\n?\s*\? Row\([\s\S]{0,300}CircularProgressIndicator/.test(DESK));
check('it warns against pressing again — the orphan-sheet lesson',
  /press again; the seconds above are still counting/.test(DESK));
check('it sets expectations about the two-minute wait',
  /up to two minutes/.test(DESK));
check('errors are selectable so they can be copied to us',
  /SelectableText\(_gwResult/.test(DESK));

// ── 16 AUGUST: THE FEEDBACK WAS THERE AND NOBODY COULD SEE IT ────────
//
// Every assertion above passed while the dry run and Sync tabs showed
// NOTHING for 84 and 95 seconds. The spinner existed; it rendered inside
// the scrolling form, directly under the gateway buttons, which sit near
// the bottom of a long dialog. An operator scrolled down far enough to
// press the button had the only feedback one row below the fold.
//
// Feedback that can be scrolled out of sight is not feedback, so it is
// now outside the scroll view — and the operator gave up before either
// call's own timeout fired, so it also carries a clock.
check('the status strip is pinned OUTSIDE the scrolling form',
  /_gwStatusStrip\(\),\s*\n\s*Flexible\(\s*\n\s*child: SingleChildScrollView/
    .test(DESK),
  'the progress line can be scrolled off the screen again');
check('the strip is built before the form, not after it',
  DESK.indexOf('_gwStatusStrip(),') < DESK.indexOf('Supplies which services?'));
check('a running call reports its elapsed seconds',
  /\$\{_gwSeconds\}s elapsed/.test(DESK),
  'a spinner cannot tell a slow call from a dead one');
check('and the clock actually ticks',
  /Timer\.periodic\(const Duration\(seconds: 1\)/.test(DESK));
check('the ticker is cancelled when the dialog goes away',
  /_gwTicker\?\.cancel\(\);\s*\n\s*_name\.dispose\(\)/.test(DESK));
check('the wording tells the operator the count is the proof',
  /still counting/.test(DESK));
check('a long per-tab report scrolls inside its own box',
  /maxHeight: 170[\s\S]{0,400}SelectableText\(_gwResult/.test(DESK),
  'a long result would push the form off the screen');

console.log('\n16 Aug — a press that vanishes leaves a trace anyway');

// The two buttons appeared dead AND the vendor record showed nothing,
// so "the handler never ran" and "the call never came back" could not
// be told apart. They are different problems with different fixes.
check('starting a gateway call stamps the vendor record',
  /'lastGatewayAttemptAt': FieldValue\.serverTimestamp\(\)/.test(DESK));
check('with the name of the button that was pressed',
  /'lastGatewayAction': operation/.test(DESK));
check('recording the attempt can never block the attempt',
  /'lastGatewayAction': operation,[\s\S]{0,80}\.then\(\(_\) \{\}, onError: \(Object e\) \{/.test(DESK),
  'a failed trace write must not be why the work does not happen');
check('the list says when a call started and never finished',
  /String _unfinishedGateway\(Vendor v\)/.test(DESK) &&
  /no result recorded/.test(DESK));
check('and stays quiet once a result has landed',
  /if \(done != null && !done\.isBefore\(started\)\) return '';/.test(DESK));
check('an old attempt is history, not a call in flight',
  /Duration\(hours: 6\)/.test(DESK));
{
  const MODEL2 = readFileSync(`${ROOT}/lib/data/models/vendor.dart`, 'utf8');
  check('the model carries the attempt stamp',
    /final DateTime\? lastGatewayAttemptAt;/.test(MODEL2));
  // Written by the server, read by the client: a server timestamp comes
  // back as a Timestamp object, not the ISO string every other field
  // uses. Parsing only strings would drop the one value whose whole job
  // is to prove the button was pressed.
  check('and reads a server timestamp as well as an ISO string',
    /DateTime\? _dateFrom\(Object\? v\)/.test(MODEL2) &&
    /\(v as dynamic\)\.toDate\(\)/.test(MODEL2));
}

// The dry run has to be REACHABLE, not just implemented. The gateway
// action and the server forward both existed with no button, so the
// only way to run it was a hand-crafted API call — and a review step
// nobody can reach is not a review step.
check('the dry run has a button, not just an action',
  /Plan migration \(dry run\)/.test(DESK));
check('and its handler applies nothing',
  /'action': 'planMigration'/.test(DESK) &&
  /DRY RUN — nothing was changed/.test(DESK));

console.log('\nD7 — the template line says what it means');

check('template health is reported per EVENT, not as a bare count',
  /event'\s*\n?\s*'\$\{covered\.length == 1/.test(DESK) ||
  /covered\.join\(', '\)/.test(DESK));
check('the misleading "N live for new requests" wording is gone',
  // Matches the rendered STRING, not the comment above it explaining
  // why the string was removed.
  !/'\$newReq live for new requests'/.test(DESK) &&
  !/\$newReq live for new/.test(DESK),
  'this read as "3 of 4 are dead" when all four were working');
check('disabled templates are counted separately from uncovered events',
  /disabled > 0 \? ' · \$disabled disabled'/.test(DESK));

console.log(`\nvendorhealth: ${pass} passed, ${fail} failed`);
if (fail) process.exit(1);
