// One entry means all its lines: the screens no longer write a voucher's
// `voided`, `approved` or `amountPkr` themselves.
//
// ── WHAT THIS IS FOR ───────────────────────────────────────────────────
//
// Release 3 puts every change of a ledger entry through one place,
// lib/features/admin/ledger_entry_actions.dart, which plans the whole
// entry (lib/data/ledger_entry.dart) and writes it in one transaction
// (lib/data/ledger_entry_writer.dart). A screen that still writes
// `{'voided': true}` on one line, approves one line, or changes an
// amount in place, brings back the half-voided journal and the receipt
// whose invoice still counts its money — the faults the audit found.
//
// Static, like voucherperm.test.mjs: the files are read, not run.
//
//   node tool/rules/entrywrite.test.mjs
import { existsSync, readFileSync } from 'node:fs';

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const read = (p) => (existsSync(`${ROOT}/${p}`)
  ? readFileSync(`${ROOT}/${p}`, 'utf8') : null);

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};
const lineOf = (src, index) => src.slice(0, index).split('\n').length;
/** Every line of [src] where [re] matches, as "L<n>: <text>". */
const hits = (src, re) => {
  const out = [];
  for (const m of src.matchAll(new RegExp(re.source, 'g' + re.flags.replace('g', '')))) {
    const n = lineOf(src, m.index);
    out.push(`L${n}: ${src.split('\n')[n - 1].trim().slice(0, 90)}`);
  }
  return out;
};

// ── 1. The screens write none of the three fields on a voucher ─────────

const SCREENS = [
  'lib/features/admin/admin_finance.dart',
  'lib/features/admin/finance_statement.dart',
  'lib/features/admin/general_ledger.dart',
  'lib/features/admin/service_entry_dialog.dart',
];
// A map key, not the string in a ternary (`voided ? 'voided' : 'un-voided'`).
const WRITES = [
  ["'voided' as a map key", /(?<!\?\s*)'voided'\s*:/],
  ["'approved': true", /(?<!\?\s*)'approved'\s*:\s*true/],
  ["'amountPkr' as a map key", /(?<!\?\s*)'amountPkr'\s*:/],
];
for (const file of SCREENS) {
  const src = read(file);
  check(`${file} is there`, src !== null);
  if (src === null) continue;
  for (const [what, re] of WRITES) {
    const found = hits(src, re);
    check(`${file} writes no ${what}`, found.length === 0, found.join('; '));
  }
}

// ── 2. The actions file changes an amount only by a correction ─────────

const ACTIONS = 'lib/features/admin/ledger_entry_actions.dart';
{
  const src = read(ACTIONS);
  if (src === null) {
    console.log(`  info  ${ACTIONS} is not there yet: nothing to hold`);
  } else {
    // The nearest top-level declaration before each write must be the
    // correction (its name carries "correct").
    const decl = /^(?:Future<[^\n]*?>|void|bool|Widget|String|Map<[^\n]*?>|\w+)\s+(_?\w+)\s*\(/gm;
    const decls = [...src.matchAll(decl)].map((m) => ({ at: m.index, name: m[1] }));
    const owner = (at) => decls.filter((d) => d.at < at).pop()?.name ?? '';
    const bad = [];
    for (const m of src.matchAll(/'amountPkr'\s*:/g)) {
      const name = owner(m.index);
      if (!/correct/i.test(name)) bad.push(`L${lineOf(src, m.index)} in ${name || '(top)'}`);
    }
    check(`${ACTIONS} writes 'amountPkr' only inside the correction`,
      bad.length === 0, bad.join('; '));
  }
}

// ── 3. The General Ledger opens the whole entry only for a live one ────

{
  const file = 'lib/features/admin/general_ledger.dart';
  const src = read(file) ?? '';
  const calls = [...src.matchAll(/showLedgerEntry\(/g)]
    // The definition, if the file holds it, is not a call.
    .filter((m) => !/\bbool\s+$/.test(src.slice(Math.max(0, m.index - 12), m.index)));
  const bare = calls.filter((m) => {
    const before = src.slice(Math.max(0, m.index - 160), m.index);
    const statement = before.slice(before.lastIndexOf(';') + 1);
    return !/!t\.voided\s*&&\s*t\.approved/.test(statement);
  }).map((m) => `L${lineOf(src, m.index)}`);
  check(`${file} calls showLedgerEntry( only behind !t.voided && t.approved`,
    calls.length > 0 && bare.length === 0,
    calls.length === 0 ? 'no call at all' : `bare at ${bare.join(', ')}`);
}

// ── 4. The statement keeps its row actions ─────────────────────────────

{
  const file = 'lib/features/admin/finance_statement.dart';
  const src = read(file) ?? '';
  check(`${file} keeps rowActions on the statement table`,
    !/rowActions\s*:\s*null/.test(src), hits(src, /rowActions\s*:\s*null/).join('; '));
}

// ── 5. The pure module stays pure ──────────────────────────────────────

{
  const file = 'lib/data/ledger_entry.dart';
  const src = read(file) ?? '';
  const flutter = hits(src, /^import\s+'(?:package:flutter\/|dart:ui)/m);
  check(`${file} imports no Flutter`, src !== '' && flutter.length === 0,
    flutter.join('; '));
  check(`${file} names the size guard kEntryVoidMaxLines as a constant`,
    /const int kEntryVoidMaxLines = \d+;/.test(src));
}

console.log(`\nentrywrite: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
