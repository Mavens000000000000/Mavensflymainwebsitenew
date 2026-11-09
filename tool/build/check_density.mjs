// Density is a decision, and decisions drift back.
//
// ── WHY THIS EXISTS ────────────────────────────────────────────────────
//
// The console's type scale already carried the dense steps — `h2Page` at
// 24, `bodyDense` at 11.5, `labelSmall` at 9. On 23 August they were
// used once each, while `h2` at 32 sat at the top of every section and
// 64 panels padded themselves at 24px. The scale was right and nothing
// used it.
//
// Fixing that once is easy. Keeping it fixed is what this guard is for:
// the next person to add a section will copy the section beside it, and
// if that section has drifted the whole console drifts with it.
//
// ── THE FLOOR ──────────────────────────────────────────────────────────
//
// Dense is not cramped. This guard checks the ceiling on spacing and
// type size; `check_contrast.mjs` checks the floor on legibility and
// `check_dialog_actions.mjs` checks that nothing collapses when it is
// laid out. All three have to pass.
//
// ── THE ESCAPE HATCH ───────────────────────────────────────────────────
//
// A surface that genuinely wants to be generous — an empty state, a
// confirmation, a welcome — says so on the line:
//
//     padding: const EdgeInsets.all(AppSpace.lg), // density: generous
//
// Deliberate and visible beats a rule with no exceptions, which is a
// rule people route around by inventing a new token.

import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join } from 'node:path';

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const CONSOLE = join(ROOT, 'lib/features/admin');
const ACK = 'density: generous';

function dartFiles(dir) {
  const out = [];
  for (const name of readdirSync(dir)) {
    const p = join(dir, name);
    if (statSync(p).isDirectory()) out.push(...dartFiles(p));
    else if (name.endsWith('.dart')) out.push(p);
  }
  return out;
}

const problems = [];
const rel = (p) => p.slice(ROOT.length + 1);

let panels = 0;
let acked = 0;

for (const file of dartFiles(CONSOLE)) {
  const lines = readFileSync(file, 'utf8').split('\n');
  lines.forEach((line, i) => {
    const at = `${rel(file)}:${i + 1}`;

    // Panel padding. 24px around every card is how six rows fit on a
    // screen that could hold twenty.
    if (/EdgeInsets\.all\(AppSpace\.(lg|xl|xxl)\)/.test(line)) {
      panels++;
      if (line.includes(ACK)) acked++;
      else {
        problems.push(
          `${at}  panel padded at AppSpace.lg or wider.\n` +
          `      Use AppSpace.md (16) where data lives, or append ` +
          `\`// ${ACK}\` if this surface is meant to breathe.`);
      }
    }

    // Section titles. h2 is 32px — a landing-page hero, at the top of
    // a screen whose job is to show rows.
    //
    // `AppType.h2().copyWith(fontSize: 22)` is ALREADY 22 and is not a
    // problem; flagging it would teach people the guard cries wolf,
    // which is how a guard gets deleted. Only a bare h2 with no size
    // override counts, and the override may wrap onto the next line.
    if (/AppType\.h2\(\)/.test(line) && !line.includes(ACK)) {
      const statement = line + ' ' + (lines[i + 1] ?? '');
      if (!/fontSize:/.test(statement)) {
        problems.push(
          `${at}  bare AppType.h2() is 32px. A console section title ` +
          `is AppType.h2Page() (24).`);
      }
    }
  });
}

// The rail used to be measured here too: the nav row padding lived in
// admin_dashboard.dart as `EdgeInsets.symmetric(horizontal: AppSpace.md,
// vertical: N)` and the guard failed over 8px vertical. That premise
// died in the 30 Oct 2026 Mavens Live redesign (dashboard rewritten,
// rail moved to lib/features/admin/widgets/admin_sidebar.dart): the
// dashboard no longer contains the rail at all, and _NavRow is now a
// fixed-height row (44) with a 2px bottom margin — there is no vertical
// padding number left to measure. The check was removed 2026-11-09
// (PR #221) rather than repointed, because repointing it at the margin
// would guard the wrong number. Row height is _NavRow's own contract;
// if the rail ever gets a padding again, re-add the measurement here.

if (problems.length) {
  console.error(
    `\nDENSITY CHECK FAILED — ${problems.length} problem(s):\n`);
  for (const p of problems) console.error(`  ${p}`);
  console.error(
    `\nThe console is an application, not a page. Dense where data ` +
    `lives,\ngenerous where decisions are made — and say which is ` +
    `which on the line.\n`);
  process.exit(1);
}

console.log(
  `density check: ${panels} wide-padded surface(s), all ${acked} ` +
  `acknowledged;\n  section titles at h2Page`);
