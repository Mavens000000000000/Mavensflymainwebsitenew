#!/usr/bin/env node
/**
 * Every Firestore query this codebase issues, and whether it needs a
 * composite index that has been declared.
 *
 * ── WHY THIS EXISTS ────────────────────────────────────────────────────
 *
 * Firestore indexes every field of every document automatically, so most
 * queries just work. The exceptions need a COMPOSITE index, which does
 * not exist until somebody creates it — and the failure has a shape that
 * is uniquely bad for this project:
 *
 *   - the emulator creates missing composite indexes ON DEMAND, so every
 *     rig in tool/rules passes;
 *   - production throws FAILED_PRECONDITION with a console link;
 *   - the code path that throws is usually a cron or a listener, so the
 *     first symptom is not an error page, it is a supplier who was never
 *     messaged.
 *
 * That is the same class of silent failure the read meter and the health
 * routes exist to end, arriving through a different door. So the rule is
 * enforced at build time: if a query needs a composite index, the index
 * must be declared in firestore.indexes.json, in the repository, where a
 * fresh environment can be rebuilt from it.
 *
 * ── WHAT NEEDS A COMPOSITE INDEX ───────────────────────────────────────
 *
 * The rule that is easy to get wrong — and that the first draft of this
 * file DID get wrong — is that stacking equality filters is free.
 * Firestore serves compound equality queries from the automatic
 * single-field indexes:
 *
 *   .where('refNo', '==', x).where('voucher', '==', y)      // no index
 *
 * is documented as supported by single-field indexes. Inequalities are
 * what cost an index, because a range scan can only be driven from one
 * ordered index at a time. A composite index is required when:
 *
 *   - an inequality (<, <=, >, >=, !=, not-in) is combined with ANY
 *     other filter, or with an order on a different field;
 *   - two or more fields carry inequalities;
 *   - an array-contains filter is combined with any other filter or an
 *     order;
 *   - results are ordered by a field that is not the one equality-
 *     filtered field;
 *   - results are ordered by two or more fields.
 *
 * `limit`, `startAfter` and friends never change the answer.
 *
 * ── WHAT IT REPORTS TODAY ──────────────────────────────────────────────
 *
 * Zero. Every query in functions/, server/ and lib/ filters at most one
 * field and orders by at most one, which is why production has never
 * needed an index link — a fact worth holding on to rather than
 * rediscovering. This script is what keeps it true.
 */

import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join, relative } from 'node:path';

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const SOURCES = ['functions', 'server', 'lib'];
const SKIP_DIRS = new Set(['node_modules', '.git', 'build', '.dart_tool']);
const EXTS = ['.js', '.dart'];

function walk(dir, out = []) {
  let entries;
  try { entries = readdirSync(dir); } catch { return out; }
  for (const name of entries) {
    if (SKIP_DIRS.has(name)) continue;
    const p = join(dir, name);
    const st = statSync(p);
    if (st.isDirectory()) walk(p, out);
    else if (EXTS.some((e) => name.endsWith(e))) out.push(p);
  }
  return out;
}

/**
 * Comments are stripped before parsing — this file's own doc comment
 * contains the words `.where(` and `.orderBy(`, and so do several of the
 * explanatory comments in functions/. A checker that flagged prose would
 * be trained away within a week.
 */
function stripComments(src) {
  let out = '';
  let i = 0;
  let mode = 'code';
  while (i < src.length) {
    const c = src[i];
    const n = src[i + 1];
    if (mode === 'code') {
      if (c === '/' && n === '/') { mode = 'line'; i += 2; continue; }
      if (c === '/' && n === '*') { mode = 'block'; i += 2; continue; }
      if (c === '"' || c === "'" || c === '`') {
        // Keep strings: collection names live in them.
        const quote = c;
        out += c; i += 1;
        while (i < src.length) {
          if (src[i] === '\\') { out += src[i] + (src[i + 1] || ''); i += 2; continue; }
          out += src[i];
          if (src[i] === quote) { i += 1; break; }
          i += 1;
        }
        continue;
      }
      out += c; i += 1;
      continue;
    }
    if (mode === 'line') {
      if (c === '\n') { mode = 'code'; out += '\n'; }
      i += 1;
      continue;
    }
    // block
    if (c === '*' && n === '/') { mode = 'code'; i += 2; continue; }
    if (c === '\n') out += '\n';
    i += 1;
  }
  return out;
}

/** Balanced-paren argument text starting at the '(' index. */
function readArgs(src, open) {
  let depth = 0;
  for (let i = open; i < src.length; i += 1) {
    const c = src[i];
    if (c === '"' || c === "'" || c === '`') {
      const quote = c;
      i += 1;
      while (i < src.length && src[i] !== quote) {
        if (src[i] === '\\') i += 1;
        i += 1;
      }
      continue;
    }
    if (c === '(') depth += 1;
    else if (c === ')') {
      depth -= 1;
      if (depth === 0) return { text: src.slice(open + 1, i), end: i + 1 };
    }
  }
  return { text: '', end: open + 1 };
}

const FIRST_ARG = /^\s*['"]([^'"]+)['"]/;

/**
 * Which KIND of filter a `where` is — the distinction the whole rule
 * turns on. Both dialects appear in this repository: the Admin SDK's
 * positional operator (`where("a", ">=", x)`) and the Flutter plugin's
 * named argument (`where('a', isGreaterThan: x)`).
 */
const RANGE_OPS = new Set(['<', '<=', '>', '>=', '!=', 'not-in']);
const ARRAY_OPS = new Set(['array-contains', 'array-contains-any']);
const DART_RANGE = /\b(isLessThan|isLessThanOrEqualTo|isGreaterThan|isGreaterThanOrEqualTo|isNotEqualTo|whereNotIn)\s*:/;
const DART_ARRAY = /\b(arrayContains|arrayContainsAny)\s*:/;
const DART_EQUAL = /\b(isEqualTo|whereIn|isNull)\s*:/;

function filterKind(argText) {
  const positional = /^\s*(?:['"][^'"]*['"]|[A-Za-z0-9_.$]+)\s*,\s*['"]([^'"]+)['"]/
    .exec(argText);
  if (positional) {
    const op = positional[1];
    if (RANGE_OPS.has(op)) return 'range';
    if (ARRAY_OPS.has(op)) return 'array';
    return 'equality';
  }
  if (DART_RANGE.test(argText)) return 'range';
  if (DART_ARRAY.test(argText)) return 'array';
  if (DART_EQUAL.test(argText)) return 'equality';
  // An operator this parser cannot read is treated as a range: the
  // conservative direction, since a range is what costs an index.
  return 'range';
}

/**
 * Walk a query chain from a `.collection(...)` call, collecting the
 * clauses that decide indexing. Stops at anything that is not a query
 * builder — `.get()`, `.snapshots()`, `.doc()` and so on — because a
 * `.doc()` mid-chain starts a NEW query below it.
 */
function readChain(src, from) {
  const wheres = [];
  const orders = [];
  let i = from;
  for (;;) {
    const m = /^\s*\.\s*(where|orderBy|limit|startAfter|startAt|endBefore|endAt)\s*\(/
      .exec(src.slice(i));
    if (!m) break;
    const open = i + m.index + m[0].length - 1;
    const { text, end } = readArgs(src, open);
    const method = m[1];
    if (method === 'where') {
      const f = FIRST_ARG.exec(text);
      // A filter on a computed field name (vendor-pull resolves a
      // request by "number" or "requestRef" in a loop) still counts as
      // ONE filtered field per call — which is all the rule below needs.
      wheres.push({ field: f ? f[1] : '<dynamic>', kind: filterKind(text) });
    } else if (method === 'orderBy') {
      const f = FIRST_ARG.exec(text);
      orders.push(f ? f[1] : '<dynamic>');
    }
    i = end;
  }
  return { wheres, orders, end: i };
}

/**
 * Does this shape need a composite index?
 *
 * Conservative where it cannot tell: an unreadable operator is treated
 * as a range, and a `<dynamic>` field name is distinct from every other
 * field. A false alarm costs one declared index nobody uses; a miss
 * costs a cron that throws in production and a supplier nobody messaged.
 */
function needsComposite({ wheres, orders }) {
  const eq = new Set(wheres.filter((w) => w.kind === 'equality')
    .map((w) => w.field));
  const range = new Set(wheres.filter((w) => w.kind === 'range')
    .map((w) => w.field));
  const array = new Set(wheres.filter((w) => w.kind === 'array')
    .map((w) => w.field));

  // Two orders, or two inequality fields, always cost an index.
  if (orders.length > 1) return true;
  if (range.size > 1) return true;
  // array-contains does not combine with anything for free.
  if (array.size && (eq.size || range.size || orders.length)) return true;
  // An inequality alongside any other filter.
  if (range.size && eq.size) return true;
  if (orders.length === 1) {
    const by = orders[0];
    // A range scan can only be driven from the index it is ordered on.
    if (range.size) return !range.has(by);
    // Equality filters plus an order on some OTHER field: the classic
    // "filter then sort" that the console link is always about.
    if (eq.size) return !eq.has(by);
    return false;
  }
  // Any number of pure equality filters, no ordering: single-field
  // indexes serve this. (See the header — this is the rule that looks
  // wrong and is right.)
  return false;
}

const COLLECTION = /\.\s*(collection|collectionGroup)\s*\(/g;

function scanFile(path) {
  const raw = readFileSync(path, 'utf8');
  const src = stripComments(raw);
  const found = [];
  COLLECTION.lastIndex = 0;
  let m;
  while ((m = COLLECTION.exec(src))) {
    const open = m.index + m[0].length - 1;
    const { text, end } = readArgs(src, open);
    const nameMatch = FIRST_ARG.exec(text);
    const chain = readChain(src, end);
    if (!chain.wheres.length && !chain.orders.length) continue;
    found.push({
      file: relative(ROOT, path),
      line: src.slice(0, m.index).split('\n').length,
      collection: nameMatch ? nameMatch[1] : '<dynamic>',
      group: m[1] === 'collectionGroup',
      ...chain,
    });
    COLLECTION.lastIndex = end;
  }
  return found;
}

/** A declared index, as a comparable key. */
function indexKey(collection, fields) {
  return `${collection}::${fields.join(',')}`;
}

function declaredKeys(spec) {
  const keys = new Set();
  for (const idx of (spec.indexes || [])) {
    const fields = (idx.fields || [])
      .map((f) => f.fieldPath)
      .filter(Boolean);
    keys.add(indexKey(idx.collectionGroup, fields));
  }
  return keys;
}

/**
 * The field order a composite index must be declared in: equality
 * filters first, then the inequality, then the ordered field. Firestore
 * rejects any other arrangement, so producing it here is what makes the
 * failure message copy-pasteable rather than a starting point.
 */
function indexFields(q) {
  const eq = q.wheres.filter((w) => w.kind === 'equality').map((w) => w.field);
  const rest = q.wheres.filter((w) => w.kind !== 'equality').map((w) => w.field);
  const all = [...new Set([...eq, ...rest])];
  return all.concat(q.orders.filter((o) => !all.includes(o)));
}

/** Analyse a source string directly — what the rule rig exercises. */
function analyseSource(src, label = '<memory>') {
  const clean = stripComments(src);
  const found = [];
  const re = new RegExp(COLLECTION.source, 'g');
  let m;
  while ((m = re.exec(clean))) {
    const open = m.index + m[0].length - 1;
    const { text, end } = readArgs(clean, open);
    const nameMatch = FIRST_ARG.exec(text);
    const chain = readChain(clean, end);
    if (!chain.wheres.length && !chain.orders.length) continue;
    found.push({
      file: label,
      line: clean.slice(0, m.index).split('\n').length,
      collection: nameMatch ? nameMatch[1] : '<dynamic>',
      group: m[1] === 'collectionGroup',
      ...chain,
    });
    re.lastIndex = end;
  }
  return found;
}

export { analyseSource, needsComposite, indexFields, indexKey,
  declaredKeys, filterKind, stripComments };

// Importable for the rule rig; the scan below runs only when this file
// is the program. A checker whose rules cannot be unit-tested is a
// checker nobody can prove FIRES, and one that never fires reads
// exactly like one that passes.
const invokedDirectly = process.argv[1] &&
  process.argv[1].endsWith('check_indexes.mjs');
if (!invokedDirectly) {
  // eslint-disable-next-line no-empty-function
} else {

// ── run ────────────────────────────────────────────────────────────────

const files = SOURCES.flatMap((d) => walk(join(ROOT, d)));
const queries = files.flatMap(scanFile);
const needing = queries.filter(needsComposite);

let spec = { indexes: [], fieldOverrides: [] };
let specMissing = false;
try {
  spec = JSON.parse(readFileSync(join(ROOT, 'firestore.indexes.json'), 'utf8'));
} catch {
  specMissing = true;
}

const describe = (q) =>
  `${q.file}:${q.line}  ${q.collection}  ` +
  `filter=[${q.wheres.map((w) => `${w.field} (${w.kind})`).join(', ')}]  ` +
  `order=[${q.orders.join(', ')}]`;

const declared = declaredKeys(spec);
const undeclared = [];
for (const q of needing) {
  const fields = indexFields(q);
  if (!declared.has(indexKey(q.collection, fields))) {
    undeclared.push({ ...q, fields });
  }
}

console.log(`indexes: scanned ${files.length} files, ` +
  `${queries.length} queries, ${needing.length} needing a composite index`);

if (specMissing) {
  console.error('indexes: FAIL — firestore.indexes.json is missing.\n' +
    '  It is what lets a fresh Firestore project be rebuilt from the\n' +
    '  repository rather than from somebody\'s console history.');
  process.exit(1);
}

if (undeclared.length) {
  console.error('\nindexes: FAIL — these queries need a composite index ' +
    'that is not declared:\n');
  for (const q of undeclared) {
    console.error(`  ${describe(q)}`);
    console.error('    add to firestore.indexes.json:');
    console.error(`    ${JSON.stringify({
      collectionGroup: q.collection,
      queryScope: q.group ? 'COLLECTION_GROUP' : 'COLLECTION',
      fields: q.fields.map((f) => ({ fieldPath: f, order: 'ASCENDING' })),
    })}\n`);
  }
  console.error('Production throws FAILED_PRECONDITION for these; the ' +
    'emulator does not,\nso no rig in tool/rules will catch it.');
  process.exit(1);
}

// Declared-but-unused is a warning, not a failure: an index can outlive
// the query that needed it while data is still being backfilled, and
// failing the build in that window would be wrong.
const needed = new Set(needing.map((q) =>
  indexKey(q.collection, indexFields(q))));
for (const key of declared) {
  if (!needed.has(key)) {
    console.log(`indexes: note — ${key} is declared but no query uses it`);
  }
}

console.log('indexes: ok — every composite query has a declared index');

}
