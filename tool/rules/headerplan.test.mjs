// Migrating a legacy vendor sheet to the registry layout.
//
// ── THE TWO DEFECTS ────────────────────────────────────────────────────
//
// D1. Sync tabs on a legacy 33-column sheet returned, verbatim:
//        "Exception: Kolumnerna är utanför marginalerna."
//     "The columns are outside the margins" — the Apps Script project
//     locale is Swedish, so Google's own exception came back in Swedish.
//     Underneath it, the real bug: the routine wrote header 34 into a
//     grid 33 columns wide and never grew it.
//
// D2. The failed sync left the tab WORSE than it found it. Missing
//     columns were appended to the far right, so:
//
//        … Adult rate(18) … Booking submitted(31) | Fare type
//        | Child rate(32) | Infant rate(33) | Total quoted | Status …
//
//     Adult rate at 18, Child rate at 32 — thirteen columns apart, on
//     the far side of the pale-blue booking block, with Total quoted
//     landed in the middle of it.
//
//     That is not untidy, it is commercially wrong. A supplier fills the
//     adult fare, sees no child or infant field near it, and ticks
//     Submitted. The desk receives a quote that looks complete and is
//     not — which our own START HERE text names as the commonest reason
//     a quote gets rejected. The layout manufactured the error.
//
// The planner is pure, so the interesting cases are asserted here rather
// than discovered on a live supplier's sheet.
import { readFileSync } from 'node:fs';

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const GW = readFileSync(`${ROOT}/tool/sheets/mavensfly-gateway.gs`, 'utf8');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

/** The real planner, lifted from the Gateway source. */
const src = /function planHeaderOps_\(live, want, renames\) \{[\s\S]*?\n\}/
  .exec(GW)[0];
// eslint-disable-next-line no-new-func
const planHeaderOps_ = new Function(`${src}; return planHeaderOps_;`)();

const RENAMES = { Rate: 'Adult rate' };

/** Apply a plan to a plain array — the same semantics the sheet has. */
function applyOps(live, ops) {
  const cur = live.slice();
  for (const o of ops) {
    if (o.op === 'rename') cur[o.at - 1] = o.to;
    else if (o.op === 'insert') cur.splice(o.at - 1, 0, o.name);
    else if (o.op === 'move') {
      cur.splice(o.to - 1, 0, cur.splice(o.from - 1, 1)[0]);
    }
  }
  return cur;
}

console.log('\nheader plan — the observed Qasim Group Tickets tab');

// Exactly the header the brief reports, after the failed sync.
const QASIM_GROUP = [
  'Request ID', 'Sent On', 'Reply By', 'Service', 'Last updated',
  'Route', 'Airline', 'Depart date', 'Return date', 'Seats', 'Cabin',
  'Baggage', 'Deposit terms', 'Name-change policy', 'Names deadline',
  'Available', 'Adult rate', 'Currency', 'Rate basis', 'Valid until',
  'Inclusions', 'Exclusions', 'Notes', 'Attachment link', 'Submitted',
  'Booking ref', 'Booking document', 'Booking notes', 'Booking submitted',
  'Fare type', 'Child rate', 'Infant rate', 'Total quoted',
  'Status', 'Pulled at', 'Row hash', 'Booking pulled at',
];

const WANT_GROUP = [
  'Request ID', 'Sent On', 'Reply By', 'Service', 'Campaign',
  'Last updated',
  'Route', 'Airline', 'Depart date', 'Return date', 'Seats', 'Cabin',
  'Fare type', 'Baggage', 'Deposit terms', 'Name-change policy',
  'Names deadline',
  'Available', 'Adult rate', 'Child rate', 'Infant rate', 'Currency',
  'Rate basis', 'Total quoted', 'Valid until', 'Inclusions', 'Exclusions',
  'Notes', 'Attachment link', 'Submitted',
  'Booking ref', 'Booking document', 'Booking notes', 'Booking submitted',
  'Status', 'Pulled at', 'Row hash', 'Booking pulled at', 'Rate model',
];

{
  const plan = planHeaderOps_(QASIM_GROUP, WANT_GROUP, RENAMES);
  check('the plan produces exactly the registry order',
    plan.result.join('|') === WANT_GROUP.join('|'),
    plan.result.join('|'));
  check('applying the ops gives the same answer as the plan claims',
    applyOps(QASIM_GROUP, plan.ops).join('|') === plan.result.join('|'));

  const at = (n) => plan.result.indexOf(n);
  check('Campaign is immediately after Service',
    at('Campaign') === at('Service') + 1);
  check('the three rates are ADJACENT, in passenger order',
    at('Child rate') === at('Adult rate') + 1 &&
    at('Infant rate') === at('Child rate') + 1,
    `${at('Adult rate')}, ${at('Child rate')}, ${at('Infant rate')}`);
  check('Fare type sits with the request columns, before Available',
    at('Fare type') < at('Available'), String(at('Fare type')));
  check('Fare type is no longer after Booking submitted',
    at('Fare type') < at('Booking submitted'));
  check('Total quoted is out of the middle of the booking block',
    at('Total quoted') < at('Booking ref'));
  check('Booking pulled at is the last of the system block',
    at('Booking pulled at') > at('Status'));
  check('nothing vendor-facing follows the system block',
    ['Fare type', 'Adult rate', 'Child rate', 'Infant rate',
      'Total quoted', 'Submitted', 'Booking submitted']
      .every((c) => at(c) < at('Status')));
}

console.log('\nheader plan — nothing is lost, ever');

{
  const plan = planHeaderOps_(QASIM_GROUP, WANT_GROUP, RENAMES);
  // Every column that was there is still there — under its new name
  // where the registry renamed one.
  for (const col of QASIM_GROUP) {
    const expected = RENAMES[col] || col;
    check(`kept: ${col}${RENAMES[col] ? ` → ${RENAMES[col]}` : ''}`,
      plan.result.includes(expected));
  }
  check('no operation deletes anything',
    plan.ops.every((o) => o.op !== 'delete' && o.op !== 'remove'));
}

{
  // A column the sheet has and the registry does not — a note a vendor
  // added themselves. It must survive.
  const withExtra = QASIM_GROUP.concat(['Vendor internal notes']);
  const plan = planHeaderOps_(withExtra, WANT_GROUP, RENAMES);
  check('an unknown column the vendor added is preserved',
    plan.result.includes('Vendor internal notes'));
}

console.log('\nheader plan — legacy Rate is renamed, never duplicated');

{
  const legacy = ['Request ID', 'Service', 'Available', 'Rate', 'Currency'];
  const want = ['Request ID', 'Service', 'Available', 'Adult rate',
    'Child rate', 'Currency'];
  const plan = planHeaderOps_(legacy, want, RENAMES);
  const renames = plan.ops.filter((o) => o.op === 'rename');
  check('Rate is renamed in place', renames.length === 1 &&
    renames[0].from === 'Rate' && renames[0].to === 'Adult rate');
  check('and the position it occupied is kept',
    renames[0].at === 4, String(renames[0].at));
  check('no second Adult rate column is inserted',
    plan.result.filter((c) => c === 'Adult rate').length === 1);
  check('Rate is gone from the result', !plan.result.includes('Rate'));
}

{
  // A sheet that ALREADY has Adult rate must not have a stray legacy
  // Rate column renamed on top of it.
  const both = ['Available', 'Rate', 'Adult rate'];
  const plan = planHeaderOps_(both, ['Available', 'Adult rate'], RENAMES);
  check('a rename that would collide is not performed',
    plan.ops.every((o) => o.op !== 'rename'));
  check('and the legacy column is still there, not overwritten',
    plan.result.includes('Rate'));
}

console.log('\nheader plan — idempotent');

{
  const once = planHeaderOps_(QASIM_GROUP, WANT_GROUP, RENAMES);
  const twice = planHeaderOps_(once.result, WANT_GROUP, RENAMES);
  check('running it again plans NO operations',
    twice.ops.length === 0, JSON.stringify(twice.ops));
  const thrice = planHeaderOps_(twice.result, WANT_GROUP, RENAMES);
  check('and a third time is still nothing', thrice.ops.length === 0);
}

{
  const fresh = planHeaderOps_(WANT_GROUP, WANT_GROUP, RENAMES);
  check('an already-correct tab is left completely alone',
    fresh.ops.length === 0);
}

console.log('\nheader plan — the shapes that used to break it');

{
  // The original stranding: a vendor-facing column behind the system
  // block. It has to come back across.
  const stranded = ['Request ID', 'Service', 'Status', 'Pulled at',
    'Fare type'];
  const want = ['Request ID', 'Service', 'Fare type', 'Status',
    'Pulled at'];
  const plan = planHeaderOps_(stranded, want, {});
  check('a column stranded behind the system block is moved back',
    plan.result.join('|') === want.join('|'), plan.result.join('|'));
  check('by a MOVE, so its data comes with it',
    plan.ops.some((o) => o.op === 'move' && o.name === 'Fare type'));
}

{
  const empty = planHeaderOps_([], WANT_GROUP, RENAMES);
  check('an empty tab plans inserts for everything',
    empty.result.join('|') === WANT_GROUP.join('|'));
}

{
  // Reversed order — the pathological case. It must still converge.
  const reversed = WANT_GROUP.slice().reverse();
  const plan = planHeaderOps_(reversed, WANT_GROUP, {});
  check('a completely reversed header still reaches registry order',
    plan.result.join('|') === WANT_GROUP.join('|'));
  check('and applying the ops agrees',
    applyOps(reversed, plan.ops).join('|') === WANT_GROUP.join('|'));
  check('a second pass over the result is a no-op',
    planHeaderOps_(plan.result, WANT_GROUP, {}).ops.length === 0);
}

console.log('\nD1 — the grid is grown before anything is written');

check('ensureWidth_ exists', /function ensureWidth_/.test(GW));
check('it reads the sheet\'s real width', /getMaxColumns\(\)/.test(GW));
check('and grows with insertColumnsAfter',
  /insertColumnsAfter\(have, needed - have\)/.test(GW));
{
  // `reconcileHeaders_` is gone. It applied the plan to the LIVE tab one
  // operation at a time, so an interruption WAS a corruption — that is
  // how three real requests were emptied on a supplier's sheet. The
  // planner survives (it still describes the change for the dry run);
  // what changed is that nothing applies it column by column any more.
  // See migratetab.test.mjs for the rest of the atomic contract.
  const fn = /function migrateTab_\([\s\S]*?\n\}/.exec(GW)[0];
  const growAt = fn.indexOf('ensureWidth_(sheet, remap.order.length)');
  const writeAt = fn.indexOf('.setValues(remap.grid)');
  check('the grow happens BEFORE the single write',
    growAt !== -1 && writeAt !== -1 && growAt < writeAt,
    `grow ${growAt}, write ${writeAt}`);
  check('the row count is grown too, not just the width',
    /insertRowsAfter\(sheet\.getMaxRows\(\)/.test(fn),
    'a grid shorter than the remapped data would truncate rows');
}

console.log('\nD1a — the error names the tab, the column and the width');

check('errors are wrapped rather than surfaced bare',
  /function sheetError_/.test(GW));
check('the message carries the tab', /tab \\"" \+ tab \+/.test(GW));
check('the column being written', /", column " \+ col \+/.test(GW));
check('and the sheet\'s actual width',
  /" columns wide: "/.test(GW));
{
  // The manifest, not just any mention of the string in the script.
  // `timeZone` is what makes a date render in Karachi; the project's
  // LOCALE (which is what returned "Kolumnerna är utanför marginalerna")
  // is an editor setting with no manifest key, so the wrapper above is
  // what actually makes an error readable whatever language it arrives
  // in.
  const manifest = JSON.parse(
    readFileSync(`${ROOT}/tool/sheets/appsscript.json`, 'utf8'));
  check('the manifest pins the timezone rather than inheriting one',
    manifest.timeZone === 'Asia/Karachi', manifest.timeZone);
  check('and the web app still runs as the deploying owner',
    manifest.webapp.executeAs === 'USER_DEPLOYING');
  check('and stays anonymously reachable — the health check is public',
    manifest.webapp.access === 'ANYONE_ANONYMOUS');
}

console.log('\nD2 — a failure says so instead of claiming success');

// "Partial" used to be a REPORTED STATE: the migration applied ops one
// at a time and told you how many had landed before it died. That was
// honest about a design that should not have existed — a half-migrated
// tab is a damaged tab. There is no partial state left to report, so
// the assertion is now that it cannot occur.
check('a half-applied migration is no longer a state that exists',
  !/partial: true/.test(GW) && !/applied: done\.length/.test(GW),
  'the per-operation apply path is back');
check('a failure names the backup tab instead of a count of operations',
  /The tab BEFORE this ran is kept as/.test(GW));
check('a dry run returns the plan and touches nothing',
  /if \(dryRun\) \{[\s\S]{0,200}before: remap\.live, after: remap\.order/
    .test(GW));
check('the dry-run action is exposed', /case "planMigration"/.test(GW));

console.log(`\nheaderplan: ${pass} passed, ${fail} failed`);
if (fail) process.exit(1);
