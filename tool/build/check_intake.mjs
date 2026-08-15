#!/usr/bin/env node
/**
 * Every field the desk collects reaches a vendor, and every column a
 * vendor sees has something that can fill it.
 *
 * ── WHY ────────────────────────────────────────────────────────────────
 *
 * The intake form (Dart, `request_intake.dart`) and the vendor row
 * builders (JS, `vendor-row.js`) describe the same request from two
 * sides, in two languages, and nothing compared them. Two failures
 * follow, and both are silent:
 *
 *   ORPHAN FIELD  — the desk types something no column reads. The
 *     operator believes they told the supplier; the supplier never sees
 *     it. This is how a multi-city itinerary lost every date after the
 *     first (MF-REQ-20260815-9145).
 *
 *   BLANK COLUMN  — a column exists that no intake field can fill. The
 *     supplier sees an empty cell forever and eventually stops reading
 *     that column, including on the requests where it IS filled.
 *
 * Neither throws. Neither shows up in a test that checks a happy path.
 * They are only visible by putting the two lists side by side, which is
 * what this does.
 *
 * ── WHAT IT DOES NOT CLAIM ─────────────────────────────────────────────
 *
 * A column being *fillable* is not a promise it is filled: public forms
 * and the desk write different subsets, and an optional field left empty
 * is normal. This checks that a path EXISTS, which is the difference
 * between "the operator chose not to say" and "there is no way to say
 * it".
 */

import { readFileSync } from 'node:fs';

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const INTAKE = `${ROOT}/lib/features/procurement/request_intake.dart`;
const BUILDERS = `${ROOT}/functions/vendor-row.js`;
const GATEWAY = `${ROOT}/tool/sheets/mavensfly-gateway.gs`;
const MODEL = `${ROOT}/functions/sheet-model.js`;

/** `'umrah': [IntakeField('packageTier', …), …]` → {umrah: [keys]}. */
export function parseIntake(src) {
  const out = {};
  const block = /'(\w+)':\s*\[([\s\S]*?)\],\s*(?='|\})/g;
  let m;
  while ((m = block.exec(src))) {
    const keys = [...m[2].matchAll(/IntakeField\(\s*'([^']+)'/g)]
      .map((x) => x[1]);
    if (keys.length) out[m[1]] = keys;
  }
  return out;
}

/** The BUILDERS map → {service: [{column, fields:[…]}]}. */
export function parseBuilders(src) {
  const map = /const BUILDERS = \{[\s\S]*?\n\};/.exec(src);
  if (!map) return {};
  const out = {};
  for (const [, name, body] of map[0]
    .matchAll(/^ {2}(\w+): \(d\) => \(\{([\s\S]*?)^ {2}\}\),/gm)) {
    const cols = [];
    // Capture each column's WHOLE expression, not its first line: the
    // date columns are multi-line IIFEs, and reading only the opening
    // `(() => {` reports every field inside them as unread.
    const starts = [...body.matchAll(/^\s*"([^"]+)":/gm)];
    for (const [i, st] of starts.entries()) {
      const column = st[1];
      const from = st.index + st[0].length;
      const to = i + 1 < starts.length ? starts[i + 1].index : body.length;
      const expr = body.slice(from, to);
      const fields = new Set();
      for (const p of expr.matchAll(/pick\(d,\s*([^)]*)\)/g)) {
        for (const q of p[1].matchAll(/'([^']+)'|"([^"]+)"/g)) {
          fields.add(q[1] || q[2]);
        }
      }
      for (const p of expr.matchAll(/\bd\.(\w+)/g)) fields.add(p[1]);
      // Fold in whatever the named helpers read.
      for (const h of expr.matchAll(/\b(routeOf|tripTypeOf|segmentsOf)\(/g)) {
        helperReads(src, h[1]).forEach((f) => fields.add(f));
      }
      cols.push({ column, fields: [...fields], expr: expr.trim() });
    }
    out[name] = cols;
  }
  return out;
}

/**
 * Fields written by code rather than typed by the operator.
 *
 * `composeDestination`/`composeServiceType` in request_intake.dart fold
 * the per-service intake into these three flat fields on every desk
 * request, and the public forms set them directly — so a column reading
 * one of them is always fillable even though no IntakeField is named
 * for it.
 */
const COMPOSED = new Set(['city', 'country', 'hotelName', 'route',
  'destination', 'notes']);

/** Columns whose value is computed by a helper rather than picked. */
const DERIVED = /routeOf\(|tripTypeOf\(|nightsBetween\(|\(\(\) =>/;

/**
 * What a derived column actually reads.
 *
 * `"Route": routeOf(d)` names no field, but routeOf reads half a dozen.
 * Resolving the helper's OWN body is the difference between a checker
 * that reports `flight.origin` as an orphan — it is not, routeOf reads
 * it — and one anybody trusts. A checker with four false positives in
 * its first run is a checker that gets switched off.
 */
function helperReads(src, name) {
  const fn = new RegExp(`function ${name}\\(d\\)\\s*\\{([\\s\\S]*?)\\n\\}`)
    .exec(src);
  if (!fn) return [];
  const out = new Set();
  for (const p of fn[1].matchAll(/pick\(d,\s*([^)]*)\)/g)) {
    for (const q of p[1].matchAll(/'([^']+)'|"([^"]+)"/g)) {
      out.add(q[1] || q[2]);
    }
  }
  for (const p of fn[1].matchAll(/\bd\.(\w+)/g)) out.add(p[1]);
  return [...out];
}

/**
 * The Gateway's own per-service column list — a THIRD copy of the same
 * truth, in Apps Script.
 *
 * The row payload is keyed by column name and the Gateway writes it
 * against these headers, so a column the builders emit and the Gateway
 * has never heard of is silently dropped on its way into the sheet.
 * That is the same silent-loss failure as an orphan intake field, one
 * step further down the pipe, and it is invisible from either end.
 */
export function parseGatewayTabs(src) {
  const m = /var SERVICE_TABS = \{([\s\S]*?)\n\};/.exec(src);
  if (!m) return {};
  const out = {};
  for (const [, tab, body] of m[1]
    .matchAll(/"([^"]+)":\s*\[([\s\S]*?)\]/g)) {
    out[tab] = [...body.matchAll(/"([^"]+)"/g)].map((x) => x[1]);
  }
  return out;
}

/**
 * The service key → Gateway tab name map.
 *
 * It is DECLARED in sheet-model.js and imported by vendor-row.js, and
 * this used to be pointed at vendor-row.js — where the regex found an
 * import statement, matched nothing, and returned `{}`. Every service
 * then failed the `if (!tab) continue` guard below, so the Gateway
 * comparison silently checked zero columns while reporting "0 column
 * mismatches" in green. It hid three real divergences.
 *
 * That is the failure mode of every guard that can find nothing and call
 * it success, so `assertResolved` below refuses to let it happen twice.
 */
export function parseServiceTabs(src) {
  const m = /const SERVICE_TABS = \{([\s\S]*?)\n\};/.exec(src);
  if (!m) return {};
  const out = {};
  for (const [, key, tab] of m[1]
    .matchAll(/(\w+):\s*\{[^}]*tab:\s*"([^"]+)"/g)) {
    out[key] = tab;
  }
  return out;
}

/**
 * The per-service column lists, from the same file.
 *
 * A THIRD copy of the same truth after the Dart intake and the Apps
 * Script tabs — parsed rather than imported so this stays a plain text
 * check with no module graph to load.
 */
export function parseModelColumns(src) {
  const m = /const SERVICE_TABS = \{([\s\S]*?)\n\};/.exec(src);
  if (!m) return {};
  const out = {};
  for (const [, key, body] of m[1]
    .matchAll(/(\w+):\s*\{([\s\S]*?)\n {2}\},/g)) {
    const cols = /columns:\s*\[([\s\S]*?)\]/.exec(body);
    if (cols) {
      out[key] = [...cols[1].matchAll(/"([^"]+)"/g)].map((x) => x[1]);
    }
  }
  return out;
}

const intake = parseIntake(readFileSync(INTAKE, 'utf8'));
const buildersSrc = readFileSync(BUILDERS, 'utf8');
const builders = parseBuilders(buildersSrc);
const gatewayTabs = parseGatewayTabs(readFileSync(GATEWAY, 'utf8'));
const modelSrc = readFileSync(MODEL, 'utf8');
const serviceTab = parseServiceTabs(modelSrc);
const modelColumns = parseModelColumns(modelSrc);

/** Every disagreement between the three copies of the column truth. */
const unmapped = [];

/**
 * A checker that finds nothing must fail, not pass.
 *
 * This one reported green for weeks while comparing zero columns,
 * because "no services resolved" and "no mismatches" are the same
 * outcome to a loop that skips what it cannot resolve. They are not the
 * same fact, and only one of them is good news.
 */
function assertResolved(name, obj, atLeast) {
  const n = Object.keys(obj).length;
  if (n >= atLeast) return;
  console.error(`\nintake: FAIL — ${name} resolved ${n} entries, ` +
    `expected at least ${atLeast}.\nThe parser found nothing to check, ` +
    `which is a broken checker, not a clean repo.`);
  process.exit(1);
}

/**
 * The four shared column blocks, both sides.
 *
 * Per-service columns were already compared; these four were not, and
 * they are the ones every tab carries. `Campaign` was added to
 * COMMON_REQUEST_COLUMNS in JS and to the Gateway separately — two edits
 * to the same fact, with nothing checking they agreed. A block that
 * drifts here breaks every service at once rather than one.
 */
function parseBlock(src, name, decl) {
  const re = new RegExp(`${decl} ${name} = \\[([\\s\\S]*?)\\];`);
  const m = re.exec(src);
  return m ? [...m[1].matchAll(/"([^"]+)"/g)].map((x) => x[1]) : null;
}

const gwSrc = readFileSync(GATEWAY, 'utf8');
for (const block of ['COMMON_REQUEST_COLUMNS', 'QUOTE_COLUMNS',
  'BOOKING_COLUMNS', 'SYSTEM_COLUMNS']) {
  const js = parseBlock(modelSrc, block, 'const');
  const gw = parseBlock(gwSrc, block, 'var');
  if (!js || !gw) {
    console.error(`\nintake: FAIL — could not read ${block} from ` +
      `${!js ? 'sheet-model.js' : 'the Gateway'}.`);
    process.exit(1);
  }
  if (js.join('|') !== gw.join('|')) {
    unmapped.push({ service: '(all)', tab: block,
      column: `block differs\n      sheet-model: ${js.join(', ')}` +
        `\n      gateway:     ${gw.join(', ')}` });
  }
}

assertResolved('the service → tab map', serviceTab, 8);
assertResolved('the Gateway tab columns', gatewayTabs, 8);
assertResolved('the model column lists', modelColumns, 8);

// The JS column model and the Apps Script tabs, name for name AND
// position for position. Position matters because the sheet ends with a
// hidden, locked block: a column that drifts past it is present, correct
// and invisible to the supplier.
for (const [key, tab] of Object.entries(serviceTab)) {
  const want = modelColumns[key] || [];
  const have = gatewayTabs[tab] || [];
  if (want.join('|') !== have.join('|')) {
    unmapped.push({ service: key, tab,
      column: `column list differs\n      sheet-model: ${want.join(', ')}` +
        `\n      gateway:     ${have.join(', ')}` });
  }
}
for (const [service, cols] of Object.entries(builders)) {
  const tab = serviceTab[service];
  const sheetCols = gatewayTabs[tab];
  if (!tab || !sheetCols) continue;
  const have = new Set(sheetCols);
  for (const col of cols) {
    if (!have.has(col.column)) {
      unmapped.push({ service, tab, column: col.column });
    }
  }
  for (const col of sheetCols) {
    if (!cols.some((c) => c.column === col)) {
      unmapped.push({ service, tab, column: col, onlyInSheet: true });
    }
  }
}

const blanks = [];
const orphans = [];

for (const [service, cols] of Object.entries(builders)) {
  const keys = new Set(intake[service] || []);
  if (!keys.size) continue; // a service with no desk intake at all
  const readable = new Set();

  for (const col of cols) {
    if (DERIVED.test(col.expr)) {
      // Still record what the expression reads, so those keys are not
      // reported as orphans.
      col.fields.forEach((f) => readable.add(f));
      continue;
    }
    col.fields.forEach((f) => readable.add(f));
    const fillable = col.fields.some((f) => keys.has(f) || COMPOSED.has(f));
    if (!fillable) {
      blanks.push({ service, column: col.column,
        reads: col.fields.join(', ') || '(nothing)' });
    }
  }

  for (const key of keys) {
    if (!readable.has(key) && !COMPOSED.has(key)) {
      orphans.push({ service, key });
    }
  }
}

const invokedDirectly = process.argv[1] &&
  process.argv[1].endsWith('check_intake.mjs');
if (invokedDirectly) {
  console.log(`intake: ${Object.keys(builders).length} services, ` +
    `${orphans.length} orphan fields, ${blanks.length} unfillable ` +
    `columns, ${unmapped.length} column mismatches`);

  if (unmapped.length) {
    console.error('\nintake: FAIL — the builders and the Gateway sheet ' +
      'disagree about columns.\nA column the builders emit and the sheet ' +
      'does not have is dropped in silence:\n');
    for (const u of unmapped) {
      console.error(`  ${u.tab} → "${u.column}"` +
        (u.onlyInSheet ? '  (in the sheet, nothing writes it)'
          : '  (written, no column in the sheet)'));
    }
    console.error('\nAdd it to SERVICE_TABS in tool/sheets/' +
      'mavensfly-gateway.gs, bump the\nhealth version, and re-publish ' +
      'the Gateway.');
  }

  if (orphans.length) {
    console.error('\nintake: FAIL — the desk collects these and NO vendor ' +
      'column reads them.\nThe operator believes the supplier was told:\n');
    for (const o of orphans) {
      console.error(`  ${o.service}.${o.key}`);
    }
  }
  if (blanks.length) {
    console.error('\nintake: FAIL — these columns have no intake field ' +
      'that can fill them.\nThe supplier sees an empty cell on every ' +
      'request, forever:\n');
    for (const b of blanks) {
      console.error(`  ${b.service} → "${b.column}"  (reads: ${b.reads})`);
    }
  }
  if (orphans.length || blanks.length || unmapped.length) {
    console.error('\nFix by adding the IntakeField, widening the column\'s ' +
      'pick() chain,\nor removing the column. Do not leave them ' +
      'disagreeing — a silent gap\nbetween what is typed and what is ' +
      'sent is how a supplier gets a request\nthey cannot quote.');
    process.exit(1);
  }
  console.log('intake: ok — every field reaches a column, every column ' +
    'has a source');
}
