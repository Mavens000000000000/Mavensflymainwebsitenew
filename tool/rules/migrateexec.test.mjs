// The owner's acceptance test, run rather than argued.
//
// ── WHAT WAS ASKED FOR ─────────────────────────────────────────────────
//
//   "Sync tabs on the ZZ staging vendor completes on all eight tabs and
//    reports each tab. Then re-run it — it must report no changes
//    (idempotent). Then deliberately force a failure mid-run (throw on
//    tab 4) and confirm the sheet is unchanged and a named error and
//    backup tab name are reported."
//
// Every other test of this migration reads the source. That catches the
// shape going wrong again, which matters, but it cannot answer "did it
// actually leave my sheet alone when it broke" — and the only place the
// real thing runs is Google's servers, on a live supplier's rates. So
// the Gateway is loaded UNMODIFIED into a fake Apps Script
// (gs-sandbox.mjs) and the three steps are performed here.
//
// The failure is forced the honest way: the sandbox throws inside
// setValues on one tab. No flag in the Gateway, no test-only branch —
// the code under test cannot tell.
import { readFileSync } from 'node:fs';
import { loadGateway, resetStats } from './gs-sandbox.mjs';

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

const TABS = ['Hotels', 'Air Tickets', 'Transport', 'Umrah', 'Hajj',
  'Visas', 'Tours', 'Group Tickets'];

/** A vendor sheet as it looked BEFORE any of this: old column model. */
const legacyTabs = () => {
  const out = {};
  for (const t of TABS) {
    out[t] = [
      ['Request ID', 'Sent On', 'Service', 'Adults', 'Available', 'Rate',
        'Currency', 'Submitted', 'Status'],
    ];
  }
  // Air Tickets carries the three rows that were lost on 16 August.
  out['Air Tickets'] = [
    ['Request ID', 'Sent On', 'Service', 'Route (From → To)', 'Adults',
      'Available', 'Rate', 'Currency', 'Submitted', 'Status'],
    ['MF-REQ-20260814-9472', '2026-08-14', 'Air tickets', 'LHE → JED', 2,
      'Yes', '', 'PKR', false, 'AWAITING'],
    ['MF-REQ-20260815-9145', '2026-08-15', 'Air tickets', 'LHE → JED', 4,
      'Yes', 150000, 'PKR', true, 'RECEIVED'],
    ['MF-REQ-20260815-9543', '2026-08-15', 'Air tickets', 'LHE → MED', 2,
      'Yes', 199000, 'PKR', true, 'RECEIVED'],
  ];
  return out;
};

const fareOf = (grid, ref, col) => {
  const i = grid[0].indexOf(col);
  const row = grid.find((r) => r[0] === ref);
  return row ? row[i] : undefined;
};

console.log('\n1. Sync tabs on all eight tabs, reporting each one');

let firstRun;
{
  const rig = loadGateway({ drive: { ZZ: legacyTabs() } });
  resetStats();
  firstRun = rig.gw.syncVendorTabs_({ sheetId: 'ZZ', services: TABS });

  check('the call succeeds', firstRun.ok === true);
  check('every one of the eight tabs is reported',
    firstRun.tabs.length === 8, `${firstRun.tabs.length} reported`);
  check('and every one succeeded',
    firstRun.tabs.every((t) => t.ok === true),
    JSON.stringify(firstRun.tabs.filter((t) => !t.ok)));
  check('no tab is reported as failed', !firstRun.failedTabs?.length);

  const air = rig.read('ZZ', 'Air Tickets');
  check('the three requests are all still there',
    ['MF-REQ-20260814-9472', 'MF-REQ-20260815-9145', 'MF-REQ-20260815-9543']
      .every((ref) => air.some((r) => r[0] === ref)));
  check('the 150000 fare is under Adult rate',
    fareOf(air, 'MF-REQ-20260815-9145', 'Adult rate') === 150000,
    String(fareOf(air, 'MF-REQ-20260815-9145', 'Adult rate')));
  check('the 199000 fare is under Adult rate',
    fareOf(air, 'MF-REQ-20260815-9543', 'Adult rate') === 199000,
    String(fareOf(air, 'MF-REQ-20260815-9543', 'Adult rate')));
  check('the route followed its own column too',
    fareOf(air, 'MF-REQ-20260815-9543', 'Route (From → To)') === 'LHE → MED');
  check('the header is in registry order',
    air[0].join('|') === rig.gw.headersForTab_('Air Tickets').join('|'),
    air[0].join('|'));
  check('the layout check agrees, on every tab',
    rig.gw.verifyLayout_(rig.ss('ZZ')).every((t) => t.ok !== false));

  // A backup existed during the migration and is gone after it. Both
  // halves matter: kept, and the sheet fills up with copies of itself;
  // never taken, and there is nothing to restore from.
  check('no backup tab is left behind on success',
    !rig.tabNames('ZZ').some((n) => n.includes('backup')),
    rig.tabNames('ZZ').filter((n) => n.includes('backup')).join(', '));

  // The old migration did roughly eight API calls per row and ran past
  // two minutes on three rows. Nothing here scales with row count.
  check('the whole sheet costs a bounded number of writes',
    rig.stats.setValues <= 60,
    `${rig.stats.setValues} setValues for 8 tabs`);
  check('and a bounded number of reads',
    rig.stats.getValues <= 120, `${rig.stats.getValues} getValues`);
}

console.log('\n2. Re-run it — nothing should change');

{
  const rig = loadGateway({ drive: { ZZ: legacyTabs() } });
  resetStats();
  rig.gw.syncVendorTabs_({ sheetId: 'ZZ', services: TABS });
  const firstCost = rig.stats.getRange;
  const before = TABS.map((t) => JSON.stringify(rig.read('ZZ', t)));

  resetStats();
  const again = rig.gw.syncVendorTabs_({ sheetId: 'ZZ', services: TABS });

  check('the second run succeeds', again.ok === true);
  check('and reports every tab as unchanged',
    again.tabs.filter((t) => t.unchanged).length === 8,
    JSON.stringify(again.tabs.map((t) => `${t.tab}:${!!t.unchanged}`)));
  check('the tabs are byte-identical afterwards',
    TABS.every((t, i) => JSON.stringify(rig.read('ZZ', t)) === before[i]));
  check('an unchanged tab is not backed up',
    rig.stats.copyTo === 0, `${rig.stats.copyTo} copies`);
  // Idempotence has to be CHEAP, or nobody will press the button twice
  // and the "just run it again" advice is worthless. The one write left
  // is START HERE, the instruction tab, rewritten once for the whole
  // spreadsheet — not once per tab, and not on any tab holding data.
  check('and costs at most one write for the whole sheet',
    rig.stats.setValues <= 1, `${rig.stats.setValues} setValues for 8 tabs`);
  {
    const before = rig.stats.setValues;
    rig.gw.migrateTab_(rig.ss('ZZ'), rig.ss('ZZ').getSheetByName('Hotels'),
      rig.gw.headersForTab_('Hotels'), false);
    check('the migration itself writes nothing to an unchanged tab',
      rig.stats.setValues === before,
      `${rig.stats.setValues - before} writes`);
  }

  // ── WHY EIGHTY-FOUR SECONDS ────────────────────────────────────────
  //
  // The colours, dropdowns, protections and conditional rules are about
  // thirty round trips to Google per tab and never change between runs.
  // Eight tabs is ~240, which is where the eighty-plus seconds went on a
  // sheet with no data in it at all — and to the operator that was
  // indistinguishable from a dead button.
  //
  // A tab now records the format version it was painted with and is
  // skipped when its layout was already correct. These numbers are the
  // point of the change, so they are asserted rather than described.
  check('a repeat sync costs a fraction of the round trips',
    rig.stats.getRange <= 60 && rig.stats.getRange < firstCost / 4,
    `${rig.stats.getRange} range operations, against ${firstCost} on the ` +
    'first run');
  {
    const cheap = rig.stats.getRange;
    resetStats();
    rig.gw.syncVendorTabs_({ sheetId: 'ZZ', services: TABS, force: true });
    check('and force:true still repaints everything',
      rig.stats.getRange > cheap * 3,
      `forced ${rig.stats.getRange} vs skipped ${cheap}`);
  }

  const dry = rig.gw.planMigration_({ sheetId: 'ZZ', services: TABS });
  check('the dry run agrees there is nothing to do',
    dry.tabs.every((t) => (t.ops || []).length === 0),
    JSON.stringify(dry.tabs.map((t) => [t.tab, (t.ops || []).length])));
  check('and it is marked as a dry run', dry.dryRun === true);
}

console.log('\n3. Force a failure on tab 4 — the sheet must be untouched');

{
  const rig = loadGateway({ drive: { ZZ: legacyTabs() } });
  const target = TABS[3]; // Umrah
  const before = JSON.stringify(rig.read('ZZ', target));
  const beforeAll = TABS.map((t) => JSON.stringify(rig.read('ZZ', t)));

  // The sandbox throws inside setValues. The Gateway cannot see this
  // coming and has no branch for it.
  rig.ss('ZZ').getSheetByName(target).throwOnSetValues = true;

  const r = rig.gw.syncVendorTabs_({ sheetId: 'ZZ', services: TABS });

  const bad = r.tabs.find((t) => t.tab === target);
  check('the failing tab is reported as failed', bad && bad.ok === false,
    JSON.stringify(bad));
  check('the error names the tab', /Umrah/.test(String(bad?.error)),
    String(bad?.error));
  check('and names a backup tab to restore from',
    /restore from it/.test(String(bad?.error)) && !!bad?.backup,
    String(bad?.error));
  check('the named backup actually EXISTS on the sheet',
    rig.tabNames('ZZ').includes(bad?.backup),
    `looked for "${bad?.backup}" in ${rig.tabNames('ZZ').join(', ')}`);
  check('the backup holds the tab as it was before the attempt',
    JSON.stringify(
      rig.read('ZZ', bad?.backup)) === before,
    'the backup is not a faithful copy');
  check('the live tab itself is unchanged',
    JSON.stringify(rig.read('ZZ', target)) === before,
    'the failing tab was left half-written');

  // A failure on tab four must not decide anything about tabs five to
  // eight. Each tab is its own transaction.
  const others = r.tabs.filter((t) => t.tab !== target);
  check('the other seven tabs still ran', others.length === 7);
  check('and all of them succeeded',
    others.every((t) => t.ok === true),
    JSON.stringify(others.filter((t) => !t.ok)));
  check('including the ones AFTER the failure',
    r.tabs.slice(4).every((t) => t.ok === true));
  check('the failure is surfaced to the caller as a list',
    Array.isArray(r.failedTabs) && r.failedTabs.length === 1,
    JSON.stringify(r.failedTabs));
  check('every OTHER tab was migrated properly',
    TABS.filter((t) => t !== target).every((t, i) =>
      JSON.stringify(rig.read('ZZ', t)) !==
        beforeAll[TABS.indexOf(t)]));
}

console.log('\n4. A backup that cannot be taken stops the migration dead');

{
  const rig = loadGateway({ drive: { ZZ: legacyTabs() } });
  const sheet = rig.ss('ZZ').getSheetByName('Hotels');
  const before = JSON.stringify(rig.read('ZZ', 'Hotels'));
  sheet.copyTo = () => { throw new Error('Drive is out of space'); };

  const r = rig.gw.migrateTab_(rig.ss('ZZ'), sheet,
    rig.gw.headersForTab_('Hotels'), false);

  check('it reports a failure', r.ok === false);
  check('and says plainly that nothing was changed',
    /nothing was changed/.test(String(r.error)), String(r.error));
  check('the tab is untouched',
    JSON.stringify(rig.read('ZZ', 'Hotels')) === before);
}

console.log('\n5. Sharing, executed');

{
  const rig = loadGateway({ drive: { ZZ: legacyTabs() } });
  const file = rig.files.get('ZZ');

  check('a private sheet reports itself private',
    rig.gw.exposure_(rig.env.DriveApp.getFileById('ZZ')).public === false);

  // What was actually done to a supplier's sheet this morning.
  file.sharing = 'ANYONE_WITH_LINK';
  file.permission = 'EDIT';
  const ex = rig.gw.exposure_(rig.env.DriveApp.getFileById('ZZ'));
  check('"anyone with the link, editor" reports as public', ex.public === true);
  check('and says how it is exposed',
    ex.access === 'ANYONE_WITH_LINK' && ex.permission === 'EDIT');
  check('the listing carries it, which is what the admin reads',
    rig.gw.listVendorSheets_().sheets
      .find((s) => s.id === 'ZZ').exposure.public === true);

  const fixed = rig.gw.makeSheetPrivate_({ sheetId: 'ZZ' });
  check('one press closes it', fixed.changed === true &&
    fixed.exposure.public === false);
  check('and the vendor keeps their access',
    fixed.editors.includes('vendor@example.pk'),
    JSON.stringify(fixed.editors));
  check('a second press is a no-op, not another write',
    rig.gw.makeSheetPrivate_({ sheetId: 'ZZ' }).changed === false);
}

console.log('\n6. The locale, which was two P0s wearing one coat');

// ── WHAT WAS ACTUALLY WRONG ──────────────────────────────────────────
//
// Dates were reaching supplier sheets as "17 aug. 2026, 01:29 PKT" and
// "12 sep. 2026" — lowercase month, trailing stop, which is Dutch /
// Swedish / Norwegian. The earlier investigation checked both Google
// accounts, found English (United States), and declared the theory
// disproven. It was checking the wrong thing.
//
// Every date IS written with an explicit locale and an explicit Karachi
// time zone. It lands as a real Date VALUE carrying the number format
// `dd mmm yyyy", "hh:mm" PKT"`, and `mmm` is rendered by THE
// SPREADSHEET'S locale — a property of the file, not of the account,
// not of the script. The same property localises Apps Script's own
// error text, which is where "Kolumnerna är utanför marginalerna" came
// from. One setting, both symptoms.
{
  const rig = loadGateway({ drive: { ZZ: legacyTabs() } });
  check('a sheet can carry a non-English locale — that is the bug',
    rig.ss('ZZ').getSpreadsheetLocale() === 'nl_NL');

  rig.gw.syncVendorTabs_({ sheetId: 'ZZ', services: TABS });
  check('a sync pins it to English',
    rig.ss('ZZ').getSpreadsheetLocale() === 'en_GB',
    rig.ss('ZZ').getSpreadsheetLocale());
  check('and pins the time zone with it',
    rig.ss('ZZ').getSpreadsheetTimeZone() === 'Asia/Karachi');
}
{
  // The delivery path matters more than the sync path: a sheet that has
  // never been synced still receives requests, and those are the dates
  // a supplier actually reads.
  const rig = loadGateway({ drive: { ZZ: legacyTabs() } });
  rig.gw.syncVendorTabs_({ sheetId: 'ZZ', services: TABS });
  rig.ss('ZZ').setSpreadsheetLocale('sv_SE');
  rig.gw.migrateTab_(rig.ss('ZZ'), rig.ss('ZZ').getSheetByName('Hotels'),
    rig.gw.headersForTab_('Hotels'), false);
  const GW2 = readFileSync(
    `${ROOT}/tool/sheets/mavensfly-gateway.gs`, 'utf8');
  check('appendRequest pins the locale before it writes a date',
    /function appendRequest_\(p\) \{[\s\S]{0,600}pinSheetLocale_\(ss\)/
      .test(GW2),
    'a never-synced sheet would render every date in its own language');
  check('the locale is ONE constant, not a literal per call site',
    /var SHEET_LOCALE = "en_GB";/.test(GW2) &&
    (GW2.match(/"en_GB"/g) || []).length === 1);
}
{
  // P0-NEW-2: "#ERROR!" was sitting in Total quoted on a brand-new row,
  // before the vendor had typed anything. Whatever produced it, the
  // answer a supplier should see is a blank.
  const GW3 = readFileSync(
    `${ROOT}/tool/sheets/mavensfly-gateway.gs`, 'utf8');
  check('the total formula is error-safe by construction',
    (GW3.match(/=IFERROR\(IF\(/g) || []).length >= 2,
    'both the per-row and the batched path must be wrapped');
  check('a written row is read back and its errors scrubbed',
    /function scrubRowErrors_/.test(GW3));
  check('every Sheets error value is covered, not just the one we saw',
    /"#ERROR!", "#REF!", "#VALUE!", "#N\/A"/.test(GW3));
  check('the formula is cleared, not just the value',
    /setFormula\(""\);\s*\n\s*\}\s*\n\s*return hit;/.test(GW3),
    'leaving the formula means the error returns on the next recalc');
  check('and the caller is told rather than reported a clean delivery',
    /cellErrors: cellErrors\.length \? cellErrors : undefined/.test(GW3));
}

console.log(`\nmigrateexec: ${pass} passed, ${fail} failed`);
if (fail) process.exit(1);
