// Per-passenger-type rates, the computed total, and column placement.
//
// ── WHAT THIS IS PROTECTING ────────────────────────────────────────────
//
// The vendor sheet asked for one "Rate" while every request carried
// Adults, Children and Infants as separate counts. Airlines price all
// three differently, so a supplier quoting a family had one cell and
// three prices and picked a convention — the adult fare, a blend, or the
// total. The desk then compared those against each other as though they
// were the same measurement, and the error surfaced at the invoice.
//
// The dangerous state is not "no answer", it is "half an answer that
// looks whole": an adult fare filled, a child fare blank, and a total
// that quietly reads as the cheapest bid on the screen. Several
// assertions here exist only for that case.
//
// The layout half of the file guards a different silent failure. The
// sheet ends with a HIDDEN, LOCKED system block, and the old rule
// appended new columns to the right of everything. "Fare type" landed
// there: present, correct, and invisible to the supplier. From our side
// the header existed and the check passed.
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
const { QUOTE_COLUMNS, RATE_COLUMNS, TOTALLED_TABS, SYSTEM_COLUMNS,
  headersFor, SERVICE_TABS } = require('../../functions/sheet-model.js');

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const GW = readFileSync(`${ROOT}/tool/sheets/mavensfly-gateway.gs`, 'utf8');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

console.log('\nquote rates — the column model');

check('the single "Rate" column is gone',
  !QUOTE_COLUMNS.includes('Rate'));
check('all three passenger rates exist',
  RATE_COLUMNS.every((c) => QUOTE_COLUMNS.includes(c)),
  QUOTE_COLUMNS.join('|'));
check('they read Adult, Child, Infant in that order',
  RATE_COLUMNS.join('|') === 'Adult rate|Child rate|Infant rate');
check('the rates sit where Rate used to — right after Available',
  QUOTE_COLUMNS.indexOf('Adult rate') === QUOTE_COLUMNS.indexOf('Available') + 1,
  QUOTE_COLUMNS.join('|'));
check('Currency survived the split', QUOTE_COLUMNS.includes('Currency'));
check('Rate basis survived the split', QUOTE_COLUMNS.includes('Rate basis'));
check('Total quoted exists', QUOTE_COLUMNS.includes('Total quoted'));
check('Total quoted comes after every rate it sums',
  RATE_COLUMNS.every((c) =>
    QUOTE_COLUMNS.indexOf(c) < QUOTE_COLUMNS.indexOf('Total quoted')));
check('Submitted is still last — the tick that sends the quote',
  QUOTE_COLUMNS[QUOTE_COLUMNS.length - 1] === 'Submitted');

console.log('\nquote rates — the Gateway agrees with the JS model');

{
  const m = /var QUOTE_COLUMNS = \[([\s\S]*?)\];/.exec(GW);
  const gwCols = [...(m ? m[1] : '').matchAll(/"([^"]+)"/g)].map((x) => x[1]);
  check('Gateway QUOTE_COLUMNS matches sheet-model exactly',
    gwCols.join('|') === QUOTE_COLUMNS.join('|'),
    `gateway: ${gwCols.join('|')}`);
}
{
  const m = /var PAX_COLUMNS = \{([\s\S]*?)\n\};/.exec(GW);
  const tabs = [...(m ? m[1] : '').matchAll(/^ {2}"([^"]+)":/gm)]
    .map((x) => x[1]);
  check('the tabs that compute a total match TOTALLED_TABS',
    tabs.slice().sort().join('|') === TOTALLED_TABS.slice().sort().join('|'),
    `gateway: ${tabs.join('|')}`);
  // Multiplying a per-room-per-night rate by a head count is a confident
  // wrong number, which is worse than no number.
  check('Hotels does NOT compute a total', !tabs.includes('Hotels'));
  check('Transport does NOT compute a total', !tabs.includes('Transport'));
}
{
  // At LEAST 11 — the version this column model shipped in. Pinning the
  // exact number makes every later Gateway change fail a test about
  // rate columns, which teaches people to edit the assertion rather
  // than read it.
  const v = Number((/version: (\d+)/.exec(GW) || [])[1] || 0);
  check('the Gateway is at or past the version this shipped in',
    v >= 11, `version: ${v}`);
}

console.log('\nquote rates — the legacy migration');

// The rename used to be a special case that wrote the new label into
// the old column with setValue. It is now a declared fact the migration
// consults, which is what lets the remap carry each value along with
// its column — the fares that were lost were lost because the label and
// the data moved separately.
check('legacy "Rate" is declared as a RENAME of Adult rate',
  /var HEADER_RENAMES = \{ "Rate": "Adult rate" \};/.test(GW));
check('and there is no hand-written rename path left',
  !/setValue\("Adult rate"\)/.test(GW),
  'a second rename path is a second chance to move a label without its data');
{
  // Renaming keeps every historical value where it is and what it was.
  // The forbidden thing is deriving a total from an old single figure —
  // that would mean deciding what one number MEANT for a family of four,
  // and any answer to that is invented.
  const remap = /function remapGrid_\([\s\S]*?\n\}/.exec(GW)[0];
  check('the remap never multiplies the old figure out',
    !/\*/.test(remap.replace(/\/\*[\s\S]*?\*\//g, '')));
  check('a renamed column is not created twice',
    /live\.indexOf\(ren\[live\[i\]\]\) === -1/.test(remap),
    'a sheet holding BOTH Rate and Adult rate would collide');
}

console.log('\nquote rates — half an answer must not look whole');

// Mirrors the row mapping in functions/vendor-pull.js.
const rateFor = (row) => TOTALLED_TABS.includes(String(row.tab || ''))
  ? row['Total quoted']
  : (row['Adult rate'] || row['Rate']);

check('a complete air-ticket quote prices on the total',
  rateFor({ tab: 'Air Tickets', 'Adult rate': '115000',
    'Child rate': '92000', 'Infant rate': '15000',
    'Total quoted': '337000' }) === '337000');
check('an adult fare alone does NOT become the price',
  !rateFor({ tab: 'Air Tickets', 'Adult rate': '115000',
    'Child rate': '', 'Infant rate': '', 'Total quoted': '' }),
  'a partly-filled quote would rank as the cheapest bid');
check('and specifically does not fall back to the adult fare',
  rateFor({ tab: 'Air Tickets', 'Adult rate': '115000',
    'Total quoted': '' }) !== '115000');
check('a hotel still prices on its single rate — no total is computed',
  rateFor({ tab: 'Hotels', 'Adult rate': '48000',
    'Total quoted': '' }) === '48000');
check('a quote taken before the split still prices on legacy Rate',
  rateFor({ tab: 'Hotels', Rate: '48000' }) === '48000');

console.log('\nquote rates — Total quoted is ours, not the vendor\'s');

check('the total is written as a FORMULA, so it tracks live edits',
  /totalCell\.setFormula\(/.test(GW));
check('the total is protected against editing',
  /Total quoted — calculated \(locked\)/.test(GW));
check('the formula stays blank until every needed fare is filled',
  /COUNT\(" \+ needed\.join/.test(GW));
check('and blank unless the vendor says the rates are per person',
  /<>\\"per person\\"/.test(GW));
check('a passenger type nobody is travelling is REFUSED, not just empty',
  /requireFormulaSatisfied\("=FALSE"\)/.test(GW));
check('and the refusal explains itself',
  /no passengers of this type/.test(GW));

console.log('\nquote rates — the supplier is told the rule');

check('START HERE lists the three rate columns',
  /Adult rate, Child rate, Infant rate/.test(GW));
check('START HERE states why it matters, in the words the brief asked for',
  GW.includes('Quote each passenger type separately — we compare on the ' +
    'total, and a wrong child or infant fare is the most common reason a ' +
    'quote is rejected.'));
check('START HERE explains the greyed cells',
  /greyed rate cell/.test(GW));
check('START HERE explains why the total can be blank',
  /stays blank until every rate the request needs is filled/.test(GW));

console.log('\nlayout — a column behind the system block is an invisible column');

check('the append-to-the-far-right rule is gone',
  !/Append any missing headers to the right/.test(GW));
check('headers are reconciled against the registry order',
  /function migrateTab_/.test(GW) && /function remapGrid_/.test(GW));
// A stranded column is no longer rescued by moving it. The whole grid
// is rebuilt in registry order in memory and written once, so "stranded"
// is not a position the sheet can be left in.
check('a canonical column stranded behind the system block is rescued',
  /var order = want\.slice\(\);/.test(GW));
check('new columns arrive at their registry position',
  /from\[c\] === -1 \? "" :/.test(GW));
check('nothing is ever deleted', !/deleteColumn/.test(GW));
check('the two hand-written migrations it replaces are gone',
  !/Migration \(2026-08-12\)/.test(GW) && !/Migration \(§6\)/.test(GW));

console.log('\nlayout — verifyLayout reports position, not just presence');

check('the action exists', /case "verifyLayout"/.test(GW));
check('it carries the same sheet guard as every other action',
  /function verifyLayout_wrapped_[\s\S]{0,120}assertAllowedSheet_/.test(GW));
check('it reports MISSING columns', /missing: missing/.test(GW));
check('it reports STRANDED columns — present but unreachable',
  /stranded: stranded/.test(GW));
check('it reports MISORDERED columns', /misordered: misordered/.test(GW));
check('it reports columns the sheet has that the registry does not',
  /extra: extra/.test(GW));
check('"every header present" alone is NOT reported as ok',
  /ok: !missing\.length && !stranded\.length && !misordered\.length/.test(GW));

console.log('\nlayout — the real defect that started this');

{
  // Group Tickets gained "Fare type" and it landed behind the hidden
  // block, where the vendor could neither see nor fill it.
  const headers = headersFor('groupTicket');
  const fareAt = headers.indexOf('Fare type');
  const sysAt = headers.indexOf(SYSTEM_COLUMNS[0]);
  check('"Fare type" is a Group Tickets column', fareAt !== -1);
  check('and it belongs BEFORE the hidden system block',
    fareAt !== -1 && sysAt !== -1 && fareAt < sysAt,
    `Fare type at ${fareAt}, system block at ${sysAt}`);
}
{
  // Every service column, on every tab, must sit ahead of the block that
  // gets hidden and locked.
  let stranded = [];
  for (const key of Object.keys(SERVICE_TABS)) {
    const headers = headersFor(key);
    const sysAt = headers.indexOf(SYSTEM_COLUMNS[0]);
    for (const col of SERVICE_TABS[key].columns) {
      if (headers.indexOf(col) > sysAt) stranded.push(`${key}.${col}`);
    }
    for (const col of QUOTE_COLUMNS) {
      if (headers.indexOf(col) > sysAt) stranded.push(`${key}.${col}`);
    }
  }
  check('no service or quote column on any tab lands behind the system block',
    stranded.length === 0, stranded.join(', '));
}

console.log(`\nquoterates: ${pass} passed, ${fail} failed`);
if (fail) process.exit(1);
