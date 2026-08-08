#!/usr/bin/env node
// Every looping animation must be reachable by prefers-reduced-motion.
//
// This exists because the codebase already HAD the right pattern and it
// still went wrong. Three files read the preference; three others —
// including Reveal, which wraps 75 places and is therefore very nearly
// "the page moves" — never did. Nobody removed the check from them. It
// was simply never added, because a motion primitive is written in the
// file it belongs to and there is nothing in that file to remind you.
//
// So: any file that starts an animation which repeats on its own must
// also mention AppMotion.reduced. That is a crude rule and it is meant
// to be. It cannot tell whether the check is CORRECT — a screenshot
// under the emulated preference does that — but it can guarantee the
// author of the next looping animation is made to think about it, which
// is the failure this is actually preventing.
//
// Run: node tool/build/check_motion.mjs
import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join, relative } from 'node:path';

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const LIB = join(ROOT, 'lib');

// The admin console is a private back-office tool used by staff on a
// desktop, not part of the public site, and is out of scope here.
const SKIP = /^lib\/(features\/admin|features\/account)\//;

// Loops: an animation that runs again without anyone asking it to.
// A one-shot forward() is an entrance, not continuous motion.
const LOOP = /\.repeat\s*\(|repeat:\s*true|\brepeat\(reverse:/;

// The two ways a file can be excused, both requiring a stated reason:
//   - it reads the preference itself
//   - it carries an explicit opt-out comment saying why it need not
const READS = /AppMotion\.reduced\s*\(/;
const OPT_OUT = /reduced-motion-exempt:/;

function* dart(dir) {
  for (const e of readdirSync(dir)) {
    const p = join(dir, e);
    if (statSync(p).isDirectory()) yield* dart(p);
    else if (e.endsWith('.dart')) yield p;
  }
}

const fail = [];
const ok = [];
let scanned = 0;

for (const file of dart(LIB)) {
  const rel = relative(ROOT, file);
  if (SKIP.test(rel)) continue;
  const src = readFileSync(file, 'utf8');
  if (!LOOP.test(src)) continue;
  scanned++;
  if (READS.test(src) || OPT_OUT.test(src)) { ok.push(rel); continue; }
  const line = src.split('\n').findIndex((l) => LOOP.test(l)) + 1;
  fail.push(`${rel}:${line}  starts a repeating animation and never reads AppMotion.reduced`);
}

console.log(`reduced-motion check: ${scanned} file(s) with looping animation`);
ok.forEach((f) => console.log(`  ok  ${f}`));
if (!fail.length) { console.log('\nall pass'); process.exit(0); }
console.error(`\nREDUCED-MOTION CHECK FAILED — ${fail.length}:\n`);
fail.forEach((f) => console.error(`  ${f}`));
console.error(
  '\nGate the loop on AppMotion.reduced(context) (lib/core/design/tokens.dart),\n' +
  'or, if it genuinely does not need gating, say why in a comment containing\n' +
  '"reduced-motion-exempt:" on the same file.');
process.exit(1);
