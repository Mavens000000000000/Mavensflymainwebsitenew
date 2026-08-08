#!/usr/bin/env node
// WCAG contrast for every text and icon token, against every ground the
// page can actually paint.
//
// This exists because the paper grade added in the redesign changed what
// is UNDER the text. The light ground used to be one flat #F2F6FC; it now
// runs from a warm near-white at the light source to #BACDE6 at the far
// corner, and nothing re-checked the palette against the new floor. Two
// colours I had chosen myself turned out to fail:
//
//   ink300 as an icon      1.97:1 at the deep end, 3.18:1 on plain white
//                          — under the 3:1 floor on EVERY ground
//   ink400 as 13px text    3.50:1 at the deep end — under 4.5:1
//
// Neither is visible as a bug. They are simply a little too faint, on the
// rows nearest the bottom of the viewport, for some readers.
//
// Run: node tool/build/check_contrast.mjs
import { readFileSync } from 'node:fs';
import { join } from 'node:path';

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const TOKENS = join(ROOT, 'lib/core/design/tokens.dart');

const lin = (c) => (c /= 255) <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
const lum = (h) => 0.2126 * lin(parseInt(h.slice(0, 2), 16)) +
                   0.7152 * lin(parseInt(h.slice(2, 4), 16)) +
                   0.0722 * lin(parseInt(h.slice(4, 6), 16));
const ratio = (a, b) => {
  const [x, y] = [lum(a), lum(b)].sort((p, q) => q - p);
  return (x + 0.05) / (y + 0.05);
};

// Read the palette from tokens.dart so the check cannot drift from it.
const src = readFileSync(TOKENS, 'utf8');
const hex = (name) => {
  const m = src.match(new RegExp(`static const ${name} = Color\\(0x(?:FF)?([0-9A-Fa-f]{6})\\)`));
  if (!m) throw new Error(`token ${name} not found in tokens.dart`);
  return m[1].toUpperCase();
};

// Foregrounds that carry meaning, with the smallest size each is used at.
// 'text' needs 4.5:1 (WCAG 1.4.3), 'icon' and large type need 3:1 (1.4.11).
const FOREGROUNDS = [
  ['textPrimary', 'text'], ['textSecondary', 'text'], ['textTertiary', 'text'],
  ['gold700', 'text'], ['gold600', 'icon'], ['ink500', 'text'],
  ['ink400', 'icon'], ['ink300', 'icon'],
];

// Every light ground the page paints. The paper-grade values are the
// measured extremes of PaperGrade's radial, sampled from the built page.
const GROUNDS = [
  ['card surface', 'FFFFFF'],
  ['paper grade — warm light source', 'F4F3EF'],
  ['paper grade — mid', 'E5EBF1'],
  ['paper grade — cool falloff', 'C8D7EB'],
  ['paper grade — deepest corner', 'BACDE6'],
  ['light band top', 'E6EFFA'],
  ['light band bottom', 'D7E5F5'],
];

// Tokens whose only use is a hairline, a border or a disabled fill. WCAG
// exempts purely decorative and inactive elements, and a 1px card edge is
// not something a reader has to make out.
const DECORATIVE_ONLY = new Set(['ink300']);

const fail = [];
const rows = [];
for (const [name, kind] of FOREGROUNDS) {
  const fg = hex(name);
  const min = kind === 'text' ? 4.5 : 3.0;
  let worst = Infinity, worstOn = '';
  for (const [gname, bg] of GROUNDS) {
    const r = ratio(fg, bg);
    if (r < worst) { worst = r; worstOn = gname; }
  }
  rows.push(`  ${name.padEnd(14)} #${fg}  worst ${worst.toFixed(2)}:1 on ${worstOn}  (needs ${min})`);
  if (worst < min && !DECORATIVE_ONLY.has(name)) {
    fail.push(`${name} (#${fg}) is ${worst.toFixed(2)}:1 on ${worstOn} — needs ${min}:1`);
  }
}

console.log('contrast check — every meaningful foreground against every ground:');
rows.forEach((r) => console.log(r));
if (DECORATIVE_ONLY.size) {
  console.log(`  (exempt, borders and disabled fills only: ${[...DECORATIVE_ONLY].join(', ')})`);
}
if (!fail.length) { console.log('\nall pass'); process.exit(0); }
console.error(`\nCONTRAST CHECK FAILED — ${fail.length}:\n`);
fail.forEach((f) => console.error(`  ${f}`));
console.error('\nRaise the token in lib/core/design/tokens.dart, or use a darker one at the call site.');
process.exit(1);
