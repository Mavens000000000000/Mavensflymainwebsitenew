/**
 * One list of options on both sides: functions/access.js (what the server
 * serves) and lib/data/models/access_options.dart (what the CEO ticks and
 * what a person's menu shows). Every option of the server must stand in
 * the Dart list with the same heading, words, keys, usual departments, old
 * keys and sensitivity. An option the server has no say in may stand in
 * the Dart list alone.
 *
 * RED UNTIL THE DART LIST IS THERE, and until a Dart test reads
 * fixtures/access-holds.json: that table proves that both sides READ a
 * staff record alike, which no comparison of two lists can.
 *
 * How the Dart file writes an option: named fields in any order; a list or
 * a set, typed or not; a name for a list of the same file, or spread.
 *
 *   const kSelling = ['sales', 'umrah', …];
 *   AccessOption(
 *     id: 'statements.agent',
 *     department: 'accounts',        // or an enum value of that name
 *     words: 'Agent statements',
 *     keys: ['statements.agent'],    // left out: the id
 *     usual: [...kSelling],          // ['*']: every department
 *     fallback: ['invoices.view'],   // left out: none; ['*']: everybody
 *     fallbackIn: ['visas'],         // left out: anywhere
 *     sensitive: true,               // left out: false
 *   ),
 *
 *   node tool/rules/accessparity.test.mjs
 */
import { existsSync, readFileSync, readdirSync } from 'node:fs';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const { OPTIONS, GROUPS } = require('../../functions/access.js');
const ROOT = new URL('../../', import.meta.url).pathname;
const FILE = 'lib/data/models/access_options.dart';

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};

// ── Reading a Dart list ─────────────────────────────────────────────
const words = (source) => {
  const out = [];
  const re = /\/\/[^\n]*|\/\*[\s\S]*?\*\/|r?'((?:\\.|[^'\\])*)'|r?"((?:\\.|[^"\\])*)"|\.\.\.\??|[A-Za-z_$][\w$]*(?:\.[A-Za-z_$][\w$]*)*|[^\s]/g;
  for (const m of source.matchAll(re)) {
    const said = m[1] ?? m[2];
    if (/^\/[/*]/.test(m[0])) continue;
    out.push(said === undefined ? { t: m[0] }
      : { s: said.replace(/\\u\{?([0-9a-fA-F]{4,6})\}?|\\(.)/g, (_, u, c) => (u ? String.fromCodePoint(parseInt(u, 16)) : c === 'n' ? '\n' : c)) });
  }
  return out;
};
/** The options of a Dart source, by id. */
function readOptions(source) {
  const all = words(source);
  const names = new Map();
  let i = 0;
  const value = () => {
    while (all[i] && all[i].t === 'const') i++;
    if (all[i] && all[i].t === '<') { while (all[i] && all[i].t !== '>') i++; i++; }
    const w = all[i++] || {};
    if (w.s !== undefined) {
      let text = w.s;
      while (all[i] && all[i].s !== undefined) text += all[i++].s;
      return text;
    }
    if (w.t === '[' || w.t === '{') {
      const list = [];
      while (all[i] && all[i].t !== ']' && all[i].t !== '}') {
        const spread = /^\.\.\./.test(all[i].t || '');
        if (spread) i++;
        const v = value();
        if (spread) list.push(...[].concat(v)); else list.push(v);
        if (all[i] && all[i].t === ',') i++;
      }
      i++;
      return list;
    }
    if (w.t === 'true' || w.t === 'false') return w.t === 'true';
    if (names.has(w.t)) return names.get(w.t);
    return String(w.t || '').split('.').at(-1);
  };
  // `const [type] name = [`: the lists the options may name.
  for (let k = 1; k < all.length - 1; k++) {
    if (all[k].t === '=' && /^[A-Za-z_]/.test(all[k - 1].t || '') && ['[', '{', '<', 'const'].includes(all[k + 1].t)) {
      const name = all[k - 1].t;
      i = k + 1;
      const v = value();
      if (Array.isArray(v) && v.every((x) => typeof x === 'string')) names.set(name, v);
    }
  }
  const found = new Map();
  for (let k = 0; k < all.length - 3; k++) {
    if (all[k].t !== 'AccessOption' || all[k + 1].t !== '(' || (all[k + 3] || {}).t !== ':') continue;
    i = k + 2;
    const o = {};
    while (all[i] && all[i].t !== ')') {
      const field = all[i].t;
      i += 2; // the name and its colon
      // A field that is no plain value (a function, a call) is passed over.
      const from = i;
      const v = value();
      if (all[i] && all[i].t !== ',' && all[i].t !== ')') {
        i = from;
        for (let deep = 0; all[i] && (deep > 0 || ![',', ')'].includes(all[i].t)); i++) {
          if (['(', '[', '{'].includes(all[i].t)) deep++;
          if ([')', ']', '}'].includes(all[i].t)) deep--;
        }
      } else o[field] = v;
      if (all[i] && all[i].t === ',') i++;
    }
    if (typeof o.id === 'string') found.set(o.id, o);
  }
  return found;
}

/** What differs between the server's options and a Dart source. */
function differences(source) {
  const dart = readOptions(source);
  const out = [];
  const set = (v) => JSON.stringify([...new Set([].concat(v ?? []))].sort());
  for (const o of OPTIONS) {
    const d = dart.get(o.id);
    if (!d) { out.push(`${o.id}: missing in the Dart list`); continue; }
    const say = (field, mine, his) => out.push(`${o.id}: ${field} is ${mine} on the server, ${his} in the Dart list`);
    if (d.words !== o.words) say('words', JSON.stringify(o.words), JSON.stringify(d.words));
    if (d.department !== o.department) say('department', o.department, d.department);
    if ((d.sensitive === true) !== o.sensitive) say('sensitive', o.sensitive, d.sensitive === true);
    if (set(d.keys ?? [o.id]) !== set(o.keys)) say('keys', set(o.keys), set(d.keys));
    for (const f of ['usual', 'fallback', 'fallbackIn']) if (set(d[f]) !== set(o[f])) say(f, set(o[f]), set(d[f]));
  }
  // A key of the server under another name in the console: two boxes, one right.
  const owner = new Map(OPTIONS.flatMap((o) => o.keys.map((k) => [k, o.id])));
  for (const [id, d] of dart) {
    for (const k of [].concat(d.keys ?? [])) if (owner.has(k) && owner.get(k) !== id) out.push(`${id}: carries ${k}, which is ${owner.get(k)}`);
  }
  return out;
}

console.log('\n1. the reader itself, on a list written for it');
{
  const q = (s) => (s.includes("'") ? `"${s}"` : `'${s}'`);
  const list = (v) => `[${v.map(q).join(', ')}]`;
  const plain = OPTIONS.map((o) => `  AccessOption(\n    id: ${q(o.id)},\n    department: ${q(o.department)},\n    words: ${q(o.words)},\n    keys: ${list(o.keys)},\n    usual: ${list(o.usual)},\n`
    + `    fallback: ${list(o.fallback)},\n    fallbackIn: ${list(o.fallbackIn || [])},\n    sensitive: ${o.sensitive},\n  ),`).join('\n');
  const source = `/// AccessOption(id: 'comment')\nclass AccessOption { const AccessOption({required this.id}); final String id; }\nconst kAccessOptions = <AccessOption>[\n${plain}\n];\n`;
  check(`the server's ${OPTIONS.length} options, written out, are the same list`, differences(source).length === 0, differences(source).slice(0, 5).join('\n        '));
  const other = `const kSelling = <String>{${SELLING().map(q).join(', ')}}; // seven\nconst AccessOption(\n  words: 'Agent '\n      'statements', id: "statements.agent", opens: (me) => [1, 2], usual: {...kSelling},\n`
    + `  department: OptionGroup.accounts, fallback: const ['invoices.view'])`;
  const read = readOptions(other).get('statements.agent');
  check('sets, spreads, enum names, two quotes, a function beside them', read && read.words === 'Agent statements' && read.usual.length === SELLING().length
    && read.department === 'accounts' && read.fallback.join() === 'invoices.view', JSON.stringify(read));
  const changed = [[`words: 'Agent statements'`, `words: 'Agents'`], [`id: 'costs.view'`, `id: 'costs.see'`], [`fallback: ['invoices.view']`, `fallback: ['invoices.edit']`],
    [`usual: ['hr']`, `usual: ['hr', 'sales']`], [`keys: ['costAccess.add']`, `keys: ['costAccess.view']`], [`sensitive: true`, `sensitive: false`]];
  for (const [a, b] of changed) check(`a change is seen: ${b}`, source.includes(a) && differences(source.replace(a, b)).length > 0);
}
function SELLING() { return require('../../functions/access.js').SELLING; }

console.log('\n2. the console\'s list');
const there = existsSync(ROOT + FILE);
check(`${FILE} is there`, there, 'It is written by the console\'s stream from the option ids of functions/access.js.');
if (there) {
  const source = readFileSync(ROOT + FILE, 'utf8');
  const found = readOptions(source);
  check('options were read from it', found.size > 0, 'No AccessOption(id: …) was found: see how an option is written, at the top of this rig.');
  const diff = differences(source);
  check(`the server's ${OPTIONS.length} options, the same on both sides`, diff.length === 0, diff.join('\n        '));
  check('every heading is one of the module\'s', [...found.values()].every((d) => GROUPS.some((g) => g.id === d.department)),
    [...found.values()].filter((d) => !GROUPS.some((g) => g.id === d.department)).map((d) => `${d.id}: ${d.department}`).join(', '));
}
const tests = readdirSync(`${ROOT}test`).filter((f) => f.endsWith('_test.dart'));
check('a Dart test reads fixtures/access-holds.json', tests.some((f) => readFileSync(`${ROOT}test/${f}`, 'utf8').includes('access-holds.json')),
  'Both sides must give the same answer for every row of that table (holds in access_options.dart).');

console.log(`\naccessparity: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
