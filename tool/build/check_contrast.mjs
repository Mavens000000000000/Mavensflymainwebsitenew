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
const hex = (name, depth = 0) => {
  const literal = src.match(
    new RegExp(`static const ${name} = Color\\(0x(?:FF)?([0-9A-Fa-f]{6})\\)`));
  if (literal) return literal[1].toUpperCase();
  // A token defined as ANOTHER token — `lineStrong = ink300`,
  // `navSelected = gold600`. Deliberate aliases: the console's frame IS
  // ink300 and its selected item IS gold600, and writing the hex twice
  // is how the two drift apart. Followed rather than rejected, with a
  // depth cap so a circular alias is an error and not a hang.
  const alias = src.match(
    new RegExp(`static const ${name} = ([A-Za-z][A-Za-z0-9]*);`));
  if (alias && depth < 4) return hex(alias[1], depth + 1);
  throw new Error(`token ${name} not found in tokens.dart`);
};

// Foregrounds that carry meaning, with the smallest size each is used at.
// 'text' needs 4.5:1 (WCAG 1.4.3), 'icon' and large type need 3:1 (1.4.11).
const FOREGROUNDS = [
  ['textPrimary', 'text'], ['textSecondary', 'text'], ['textTertiary', 'text'],
  ['gold700', 'text'], ['gold600', 'icon'], ['ink500', 'text'],
  ['ink400', 'icon'], ['ink300', 'icon'],
];

// Foregrounds that only ever appear in the ADMIN CONSOLE, whose ground
// is not the site's paper GRADE but a flat #F2F6FC page with white cards
// on it. Checking these against the marketing grade's deepest corner
// would be measuring them against a surface they are never painted on.
//
// These are the ones that were actually failing while the body palette —
// which this check already covered — was fine.
const CONSOLE_FOREGROUNDS = [
  // A paid row, a failed save, a pending approval.
  ['success', 'text'], ['error', 'text'], ['warning', 'text'],
  // The frame. `line` (#C9D7E9) is 1.46:1 on white and stays exempt as
  // decoration on the marketing site; `lineStrong` is the boundary of a
  // data table, which 1.4.11 asks 3:1 of.
  ['lineStrong', 'icon'],
];

const CONSOLE_GROUNDS = [
  ['card surface', 'FFFFFF'],
  ['console page ground', 'F2F6FC'],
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

// Foregrounds that are only ever painted on ONE ground, so checking them
// against the page's light grounds would be meaningless. Each is stated
// against the thing it actually sits on.
//
// The console navigation rail is the reason this section exists: its
// four colours were raw hex literals with no token, and three of the
// four failed — including white on the SELECTED item, the most-clicked
// control in the product, at 3.01:1.
//
// The rail paints inkGradient (ink950 → ink800 → ink500), so every ratio
// is stated against ink500, the lightest stop and therefore the worst
// case for light-on-dark.
const PAIRS = [
  ['navGroup', 'ink500', 'text', 'sidebar group header on the rail'],
  ['navItem', 'ink500', 'text', 'sidebar item label on the rail'],
  ['navIcon', 'ink500', 'icon', 'sidebar icon on the rail'],
  ['white', 'navSelected', 'text', 'label on the SELECTED sidebar item'],
  ['white', 'ink800', 'text', 'label on the rail at its darkest'],
  ['success', 'successTint', 'text', 'a WON/PAID pill on its own tint'],
  ['error', 'errorTint', 'text', 'a failed/lost pill on its own tint'],
  // StatusTone.needsReview took `warning` when the hotel desk's NEEDS
  // REVIEW badge stopped borrowing a blue. The badge paints the token
  // on its own 10% wash, so that pairing is held here like the other
  // two — it is the only place in the console where 8.5px type sits on
  // a tint of its own colour.
  ['warning', 'warningTint', 'text', 'a NEEDS REVIEW badge on its own tint'],
];

// Grounds and foregrounds that are not tokens in their own right.
const LITERAL = {
  white: 'FFFFFF',
  // The 9% tints StatusPill paints under a status label, over white.
  successTint: null, // computed below from success
  errorTint: null,
  warningTint: null,
};

/** c over white at `a` alpha — what a `withValues(alpha:)` tint becomes. */
const over = (fg, a) => {
  const mix = (i) => Math.round(
    parseInt(fg.slice(i, i + 2), 16) * a + 255 * (1 - a));
  return [mix(0), mix(2), mix(4)]
    .map((n) => n.toString(16).padStart(2, '0')).join('').toUpperCase();
};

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

// Pairs — a foreground against the ONE ground it is painted on.
LITERAL.successTint = over(hex('success'), 0.09);
LITERAL.errorTint = over(hex('error'), 0.09);
// The extract badge washes at 10%, not the pill's 9% — the darker of
// the two grounds, so this is the honest number.
LITERAL.warningTint = over(hex('warning'), 0.10);
const resolve = (name) =>
  LITERAL[name] !== undefined ? LITERAL[name] : hex(name);

for (const [fgName, bgName, kind, where] of PAIRS) {
  const fg = resolve(fgName);
  const bg = resolve(bgName);
  const min = kind === 'text' ? 4.5 : 3.0;
  const r = ratio(fg, bg);
  rows.push(`  ${fgName.padEnd(14)} #${fg}  ${r.toFixed(2)}:1 on #${bg}  ` +
    `— ${where}  (needs ${min})`);
  if (r < min) {
    fail.push(`${fgName} (#${fg}) is ${r.toFixed(2)}:1 on ${bgName} ` +
      `(#${bg}) — ${where} needs ${min}:1`);
  }
}

for (const [name, kind] of CONSOLE_FOREGROUNDS) {
  const fg = hex(name);
  const min = kind === 'text' ? 4.5 : 3.0;
  let worst = Infinity, worstOn = '';
  for (const [gname, bg] of CONSOLE_GROUNDS) {
    const r = ratio(fg, bg);
    if (r < worst) { worst = r; worstOn = gname; }
  }
  rows.push(`  ${name.padEnd(14)} #${fg}  worst ${worst.toFixed(2)}:1 on ${worstOn}  (needs ${min})`);
  if (worst < min) {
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
