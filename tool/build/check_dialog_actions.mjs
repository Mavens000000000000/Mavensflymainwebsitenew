#!/usr/bin/env node
// A `Spacer` in a dialog's actions is a grey rectangle where the form was.
//
// ── WHAT HAPPENED ──────────────────────────────────────────────────────
//
// `AlertDialog.actions` is an **OverflowBar**, not a Flex. `Spacer` is
// `Expanded` wearing a hat, and `Expanded` outside a Flex throws at
// LAYOUT time — not at compile time, and not in `flutter analyze`. In a
// release web build Flutter paints a thrown layout as a plain grey box.
//
// So the brand-new "Add booking" form shipped to production, and what
// the owner saw when they pressed the button was: a dialog stretched off
// the right of the screen, a grey rectangle where every field should
// have been, and the footer sentence marooned in the far corner. Nothing
// in the test suite, the analyzer or the guard chain said a word.
//
// ── THE RULE ───────────────────────────────────────────────────────────
//
// No `Spacer(` or `Expanded(` as a DIRECT child of an `actions: [...]`
// list. Nested ones are fine and common — an action's onPressed can open
// another dialog whose content is full of Expandeds, and that code is
// several Flexes deep by then. Only depth 1 is the mistake.
//
// If a dialog's buttons need something pushed to the left, the honest
// fix is to put that something in the CONTENT, where it has a bounded
// width to wrap inside.
import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join } from 'node:path';

function dartFiles(dir, out = []) {
  for (const name of readdirSync(dir)) {
    const p = join(dir, name);
    if (statSync(p).isDirectory()) dartFiles(p, out);
    else if (name.endsWith('.dart')) out.push(p);
  }
  return out;
}

const OPEN = new Set(['[', '(', '{']);
const CLOSE = new Set([']', ')', '}']);
const BANNED = ['Spacer(', 'Expanded('];

const problems = [];
let lists = 0;

for (const file of dartFiles('lib')) {
  const src = readFileSync(file, 'utf8');
  for (const m of src.matchAll(/\bactions:\s*\[/g)) {
    lists++;
    // Walk the list, tracking depth. Depth 1 is a direct child.
    let depth = 0;
    const start = m.index + m[0].length - 1;
    for (let i = start; i < src.length; i++) {
      const c = src[i];
      if (OPEN.has(c)) {
        depth++;
        if (depth === 2) {
          // We just entered a direct child. Which widget is it?
          const head = src.slice(Math.max(0, i - 12), i + 1);
          for (const banned of BANNED) {
            if (head.endsWith(banned)) {
              problems.push({
                file,
                line: src.slice(0, i).split('\n').length,
                what: banned.slice(0, -1),
              });
            }
          }
        }
        continue;
      }
      if (CLOSE.has(c)) {
        depth--;
        if (depth === 0) break;
      }
    }
  }
}

if (problems.length) {
  console.error('\ndialog-actions check FAILED — a Flex child with no Flex '
    + 'parent:\n');
  for (const p of problems) {
    console.error(`  ${p.file}:${p.line}  ${p.what} directly inside actions`);
  }
  console.error('\n`AlertDialog.actions` is an OverflowBar, not a Row. An '
    + 'Expanded (or a Spacer, which is one) throws at layout time and\n'
    + 'Flutter paints the whole dialog as a grey rectangle. Put the thing '
    + 'you were spacing away into the content instead, where it has a\n'
    + 'bounded width to wrap inside.');
  process.exit(1);
}

console.log(`dialog-actions check: ${lists} actions list(s) across lib/`);
console.log('  none puts a Flex child where there is no Flex');
