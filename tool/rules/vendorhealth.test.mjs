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
  const save = /final doc = vendor\.toMap\(\);[\s\S]{0,600}?saveDoc\(/.exec(DESK);
  check('a NEW vendor still writes enabled',
    save && /widget\.existing != null/.test(save[0]),
    'the removal must be conditional on editing an existing vendor');
}

console.log('\nvendor health — a sync failure records health, not activity');

{
  const sync = /Future<void> _syncTabs\(\) async \{[\s\S]*?\n  \}/.exec(DESK)[0];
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
  (DESK.match(/_gwOperation = '[A-Z]/g) || []).length >= 3,
  `${(DESK.match(/_gwOperation = '[A-Z]/g) || []).length} handlers`);
check('the in-progress line renders while busy',
  /if \(_gwBusy\) \{[\s\S]{0,400}CircularProgressIndicator/.test(DESK));
check('it warns against pressing again — the orphan-sheet lesson',
  /Do not press again/.test(DESK));
check('it sets expectations about the two-minute wait',
  /up to two minutes/.test(DESK));
check('errors are selectable so they can be copied to us',
  /SelectableText\(_gwResult/.test(DESK));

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
