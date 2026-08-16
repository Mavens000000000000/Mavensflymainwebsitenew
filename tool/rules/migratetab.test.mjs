// The migration that destroyed three real request rows.
//
// ── WHAT HAPPENED ──────────────────────────────────────────────────────
//
// Sync tabs on Qasim's sheet printed its in-progress line, ran for about
// two minutes, and returned "AbortError: This operation was aborted".
// Read back through the Drive API afterwards, the Air Tickets tab had
// the correct new header and every data row below it was empty:
//
//     MF-REQ-20260814-9472
//     MF-REQ-20260815-9145      (fare 150000)
//     MF-REQ-20260815-9543      (fare 199000)
//
// A clean eight-tab staging sheet with ZERO rows failed the same way, so
// it was never about data volume.
//
// Two things were wrong and only one of them was speed:
//
//   - it applied the plan to the LIVE tab one operation at a time —
//     insertColumnBefore, moveColumns, setValue — each a round trip;
//   - so an interruption was a corruption, because the tab was already
//     half-rewritten when the caller gave up.
//
// The shape that cannot do that again is read-once, compute-in-memory,
// write-once. `remapGrid_` is that computation, and it is pure, so the
// case that lost the data is assertable here rather than on a supplier's
// spreadsheet.
import { readFileSync } from 'node:fs';

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const GW = readFileSync(`${ROOT}/tool/sheets/mavensfly-gateway.gs`, 'utf8');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

const src = /function remapGrid_\(values, want, renames\) \{[\s\S]*?\n\}/
  .exec(GW)[0];
// eslint-disable-next-line no-new-func
const remapGrid_ = new Function(`${src}; return remapGrid_;`)();

const RENAMES = { Rate: 'Adult rate' };

console.log('\nmigrate — the three rows that were lost');

{
  // Qasim's Air Tickets tab as it was BEFORE the migration ran.
  const live = ['Request ID', 'Sent On', 'Service', 'Route (From → To)',
    'Adults', 'Available', 'Rate', 'Currency', 'Submitted', 'Status'];
  const values = [
    live,
    ['MF-REQ-20260814-9472', '2026-08-14', 'Air tickets', 'LHE → JED',
      '2', 'Yes', '', 'PKR', false, 'AWAITING'],
    ['MF-REQ-20260815-9145', '2026-08-15', 'Air tickets', 'LHE → JED',
      '4', 'Yes', '150000', 'PKR', true, 'RECEIVED'],
    ['MF-REQ-20260815-9543', '2026-08-15', 'Air tickets', 'LHE → MED',
      '2', 'Yes', '199000', 'PKR', true, 'RECEIVED'],
  ];
  const want = ['Request ID', 'Sent On', 'Service', 'Campaign',
    'Route (From → To)', 'Adults', 'Children', 'Infants', 'Available',
    'Adult rate', 'Child rate', 'Infant rate', 'Currency', 'Total quoted',
    'Submitted', 'Status', 'Rate model'];

  const out = remapGrid_(values, want, RENAMES);

  check('the header comes out in registry order',
    out.grid[0].join('|') === want.join('|'), out.grid[0].join('|'));
  check('there are still THREE data rows', out.grid.length === 4,
    `${out.grid.length - 1} rows`);

  const col = (name) => out.grid[0].indexOf(name);
  const row = (ref) => out.grid.find((r) => r[0] === ref);

  for (const ref of ['MF-REQ-20260814-9472', 'MF-REQ-20260815-9145',
    'MF-REQ-20260815-9543']) {
    check(`${ref} survived`, !!row(ref));
  }
  // The two that matter most: real money.
  check('the 150000 fare followed Rate → Adult rate',
    row('MF-REQ-20260815-9145')[col('Adult rate')] === '150000',
    String(row('MF-REQ-20260815-9145')[col('Adult rate')]));
  check('the 199000 fare followed Rate → Adult rate',
    row('MF-REQ-20260815-9543')[col('Adult rate')] === '199000',
    String(row('MF-REQ-20260815-9543')[col('Adult rate')]));
  check('every other value followed its own column',
    row('MF-REQ-20260815-9145')[col('Route (From → To)')] === 'LHE → JED' &&
    row('MF-REQ-20260815-9145')[col('Adults')] === '4' &&
    row('MF-REQ-20260815-9145')[col('Currency')] === 'PKR' &&
    row('MF-REQ-20260815-9145')[col('Status')] === 'RECEIVED');
  check('a boolean is carried as a boolean, not stringified',
    row('MF-REQ-20260815-9145')[col('Submitted')] === true);
  check('a column that did not exist arrives blank, not undefined',
    row('MF-REQ-20260814-9472')[col('Children')] === '' &&
    row('MF-REQ-20260814-9472')[col('Total quoted')] === '');
  check('no row is shorter than the header',
    out.grid.every((r) => r.length === out.grid[0].length));
}

console.log('\nmigrate — nothing is ever dropped');

{
  const live = ['Request ID', 'Vendor internal notes', 'Rate'];
  const values = [live, ['MF-1', 'call before 6pm', '48000']];
  const want = ['Request ID', 'Available', 'Adult rate'];
  const out = remapGrid_(values, want, RENAMES);
  check('a column the registry does not know about is kept',
    out.order.includes('Vendor internal notes'), out.order.join('|'));
  check('and it keeps its data',
    out.grid[1][out.order.indexOf('Vendor internal notes')] ===
      'call before 6pm');
  check('it is placed after the canonical block',
    out.order.indexOf('Vendor internal notes') >
      out.order.indexOf('Adult rate'));
}

console.log('\nmigrate — idempotent');

{
  const want = ['Request ID', 'Service', 'Campaign', 'Adult rate'];
  const values = [want.slice(), ['MF-1', 'Air tickets', 'Promo', '150000']];
  const once = remapGrid_(values, want, RENAMES);
  check('an already-correct tab comes out identical',
    JSON.stringify(once.grid) === JSON.stringify(values),
    JSON.stringify(once.grid));
  const twice = remapGrid_(once.grid, want, RENAMES);
  check('and a second pass changes nothing again',
    JSON.stringify(twice.grid) === JSON.stringify(once.grid));
}

console.log('\nmigrate — a header-only tab, which also failed live');

{
  // The ZZ staging case: eight tabs, zero rows. It failed too, which is
  // what proved the problem was not data volume.
  const want = ['Request ID', 'Service', 'Campaign', 'Adult rate'];
  const out = remapGrid_([['Request ID', 'Service', 'Rate']], want, RENAMES);
  check('an empty tab still produces exactly one header row',
    out.grid.length === 1);
  check('with the full registry order',
    out.grid[0].join('|') === want.join('|'), out.grid[0].join('|'));
}

{
  const out = remapGrid_([[]], ['A', 'B'], {});
  check('a completely blank tab does not throw', out.grid.length === 1);
  check('and gets the registry header', out.grid[0].join('|') === 'A|B');
}

console.log('\nmigrate — the write is atomic and backed up');

{
  const fn = /function migrateTab_\([\s\S]*?\n\}/.exec(GW)[0];

  check('the tab is read ONCE', (fn.match(/\.getValues\(\)/g) || []).length <= 2,
    `${(fn.match(/\.getValues\(\)/g) || []).length} reads`);
  check('and written in a SINGLE setValues',
    (fn.match(/\.setValues\(/g) || []).length === 1,
    `${(fn.match(/\.setValues\(/g) || []).length} writes`);
  check('there is no per-column mutation left',
    !/insertColumnBefore/.test(fn) && !/moveColumns/.test(fn),
    'a per-column operation is back in the migration path');

  // The ordering that makes an interruption survivable.
  const backupAt = fn.indexOf('copyTo(ss)');
  const writeAt = fn.indexOf('.setValues(remap.grid)');
  const dropAt = fn.indexOf('deleteSheet(backup)');
  check('the backup is taken BEFORE the write',
    backupAt !== -1 && writeAt !== -1 && backupAt < writeAt,
    `backup ${backupAt}, write ${writeAt}`);
  check('and dropped only AFTER it',
    dropAt !== -1 && dropAt > writeAt);
  check('a failed backup aborts before anything is changed',
    /could not create a backup before migrating, so nothing was/.test(fn));
  check('the backup is named in every failure so it can be restored',
    (fn.match(/restore from it/g) || []).length >= 2);
  check('the header is verified from the SHEET, not from our variables',
    /var wrote = sheet\.getRange\(1, 1, 1, remap\.order\.length\)/.test(fn));
  check('a dry run computes everything and writes nothing',
    /if \(dryRun\) \{[\s\S]{0,300}return \{ tab: tab, before: remap\.live/
      .test(fn));
  check('an unchanged tab costs no write at all',
    /unchanged: true/.test(fn));
}

console.log('\nmigrate — the per-row work is batched');

{
  const fn = /function backfillRateCells_[\s\S]*?\n\}/.exec(GW)[0];
  check('it no longer calls the per-row helper',
    !/applyRateCells_\(sheet, map, i \+ 2/.test(fn),
    'the per-row path is back — that was the two minutes');
  check('validations are written per column',
    /setDataValidations\(/.test(fn));
  check('backgrounds are written per column', /setBackgrounds\(/.test(fn));
  check('formulas are written per column', /setFormulas\(/.test(fn));
  // A whole-column write covers rows this is meant to leave alone, so
  // their current state has to be read and written back unchanged.
  check('rows already pulled keep their formatting',
    /existing\[name\]/.test(fn) && /keep\.bg\[i\]\[0\]/.test(fn));
  check('and keep their computed total',
    /existingTotals\[i\]\[0\]/.test(fn),
    'a whole-column write would otherwise blank a pulled quote total');
}

console.log('\nmigrate — one code path for the dry run and the real run');

{
  const sync = /function syncVendorTabs_\([\s\S]*?\n\}/.exec(GW)[0];
  check('syncVendorTabs takes apply:false', /p\.apply !== false/.test(sync));
  check('the dry run goes through the SAME per-tab function',
    /migrateTab_\(ss, sh, headersForTab_\(n\), true\)/.test(sync));
  check('and returns before applying anything',
    /if \(!apply\) \{[\s\S]{0,200}dryRun: true/.test(sync));
  check('a failing tab does not stop the next one',
    /catch \(err\) \{\s*\n?\s*tabResults\.push\(\{ tab: n, ok: false/.test(sync));

  const plan = /function planMigration_\([\s\S]*?\n\}/.exec(GW)[0];
  check('planMigration is syncVendorTabs with apply:false, not a copy',
    /return syncVendorTabs_\(\{[\s\S]{0,120}apply: false/.test(plan),
    'the dry run has its own migration code again');
  check('and previews exactly the tabs the caller ticked',
    /var services = p\.services;/.test(plan));

  const DESK = readFileSync(
    `${ROOT}/lib/features/admin/admin_hotel_desk.dart`, 'utf8');
  // The client must NOT send apply:false itself. A Gateway older than
  // v15 knows syncVendorTabs and not `apply`: it would ignore the flag
  // and migrate for real, turning the safe button into the destructive
  // one. `planMigration` on an old deployment answers "unknown action"
  // — refusing is the only acceptable failure mode for a safety gate.
  check('the admin dry run asks for the named safe action',
    /'action': 'planMigration',[\s\S]{0,200}'services': _tabsForServices\(\)/
      .test(DESK));
  check('and never sends apply:false over the wire',
    !/'apply': false/.test(DESK),
    'an older gateway would ignore the flag and apply the migration');
  check('the dry run is bounded too',
    /'action': 'planMigration',[\s\S]{0,300}\.timeout\(const Duration\(minutes: \d\)\)/
      .test(DESK));
  check('both gateway buttons are bounded by a timeout',
    (DESK.match(/\.timeout\(const Duration\((seconds|minutes): \d+\)\)/g) || [])
      .length >= 2);
  check('a timeout says the script may still be running',
    /STILL RUNNING after seven minutes/.test(DESK));
  check('and does NOT call it a failure',
    /this is the browser giving up, NOT the script failing/.test(DESK));
}

console.log(`\nmigratetab: ${pass} passed, ${fail} failed`);
if (fail) process.exit(1);
