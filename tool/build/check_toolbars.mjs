#!/usr/bin/env node
// A console toolbar must be able to give way.
//
// ── WHAT THIS CATCHES ──────────────────────────────────────────────────
//
// `Row(children: [ …, Spacer(), FilledButton(…), FilledButton(…) ])`.
//
// A Spacer takes the leftover width and pushes the buttons right, which
// looks correct at 1440px and is a trap everywhere else: a Spacer cannot
// go negative, and a button sized to its own label cannot shrink. So the
// moment the children need more room than the Row has, the right-hand
// end — which is where the primary action lives — is simply clipped off
// the screen. Nothing throws in a release build; the button is just not
// there.
//
// Three of these were live in the console:
//
//   Files toolbar        three segments + a margin readout that grows
//                        with the numbers + "From Booking" + "New File"
//   Quotations toolbar   a title + a sort dropdown + "Send to vendors"
//                        + "Copy for vendor sheets"
//   Reminder row         a 190px field + a 150px field + a Test button,
//                        inside a dialog now clamped to the viewport,
//                        needing 356px before the button is asked for
//
// The fix each time was a Wrap: same layout while there is room, a
// second line instead of a cliff when there is not.
//
// ── WHAT IT DELIBERATELY ALLOWS ────────────────────────────────────────
//
// A Row whose flexible child is an Expanded or a Flexible. That child
// absorbs the shortfall, so the Row has a way to give and the buttons
// keep their width. Only a Row with NO elastic child at all is a cliff.
import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join } from 'node:path';

const ROOT = 'lib/features/admin';

/** Every .dart file under a directory, recursively. */
function dartFiles(dir) {
  const out = [];
  for (const name of readdirSync(dir)) {
    const p = join(dir, name);
    if (statSync(p).isDirectory()) out.push(...dartFiles(p));
    else if (name.endsWith('.dart')) out.push(p);
  }
  return out;
}

/** Line index where the `(` opened at `start` finally closes. */
function endOfCall(lines, start) {
  let depth = 0;
  for (let j = start; j < lines.length; j++) {
    for (const ch of lines[j]) {
      if (ch === '(') depth++;
      else if (ch === ')') depth--;
    }
    if (depth === 0) return j;
  }
  return -1;
}

const BUTTON =
  /\b(FilledButton|OutlinedButton|TextButton|ElevatedButton|SegmentedButton|DropdownButton)\b/g;

const offenders = [];
let rowsScanned = 0;

for (const file of dartFiles(ROOT)) {
  const lines = readFileSync(file, 'utf8').split('\n');
  for (let i = 0; i < lines.length; i++) {
    if (!/\bRow\(/.test(lines[i])) continue;
    const end = endOfCall(lines, i);
    if (end < 0) continue;
    rowsScanned++;
    const block = lines.slice(i, end + 1).join('\n');
    if (!/\bSpacer\(\)/.test(block)) continue;
    // Something in the Row can give.
    if (/\bExpanded\(|\bFlexible\(|\bWrap\(/.test(block)) continue;
    const buttons = (block.match(BUTTON) || []).length;
    if (buttons < 2) continue;
    offenders.push(`${file}:${i + 1}  ${buttons} intrinsic-width `
      + `controls after a Spacer, and nothing in the Row can shrink`);
  }
}

console.log(`toolbar check — ${rowsScanned} Rows across ${ROOT}`);
if (offenders.length) {
  console.error('\nThese toolbars clip their right-hand buttons on a '
    + 'narrow console:\n');
  for (const o of offenders) console.error(`  ${o}`);
  console.error('\nUse a Wrap (spacing + runSpacing, drop the Spacer '
    + 'and the manual SizedBox gaps), or give the Row an Expanded child '
    + 'that can absorb the shortfall.');
  process.exit(1);
}
console.log('  no Row pushes buttons off the screen with a Spacer');
