#!/usr/bin/env node
// check_bundle_size.mjs — fail the build if the shipped web bundle grows
// past its budget. Regression guard for the Stage C bundle split.
//
// Run AFTER tool/build/precompress.mjs (it reads the .br files):
//   node tool/build/check_bundle_size.mjs [build/web]
// Exit 0 when every file is present and under budget, 1 otherwise.
//
// Budgets are the 16 Nov 2026 measured live values + ~10% headroom.
// They are REGRESSION guards, not targets: after a successful split
// wave, LOWER the main.dart.js budget in the same commit — never raise
// a budget to make a red build green without a written reason.
//
// Measured 16 Nov 2026 (live origin, brotli-11 .br files):
//   main.dart.js.br                  1,032,659 B
//   canvaskit/canvaskit.wasm.br      2,247,369 B
//   canvaskit/chromium/canvaskit.wasm.br 1,634,055 B
//   canvaskit/skwasm.wasm.br         1,206,207 B
// (The Dockerfile comment's older "1.56 MB canvaskit.wasm" figure is
// stale — the live .br served on 16 Nov 2026 is 2,247,369 B.)
// Lowered 18 Nov 2026 after Stage C Wave 2 (live 993,481 B;
// CI-built 1,014,180 B): main.dart.js.br budget 1,150,000 → 1,050,000.
// Lowered 21 Dec 2026: only the languages the app offers are in the first
// file (lib/core/i18n/flutter_words.dart), 1,055,377 B became 974,168 B:
// main.dart.js.br budget 1,050,000 to 1,020,000.
import { existsSync, statSync } from 'node:fs';
import { join } from 'node:path';

const root = process.argv[2] ?? 'build/web';

// [relative path, budget bytes, required?]
const CHECKS = [
  ['main.dart.js.br', 1020000, true],
  ['canvaskit/canvaskit.wasm.br', 2500000, false],
  ['canvaskit/chromium/canvaskit.wasm.br', 2500000, false],
  ['canvaskit/skwasm.wasm.br', 1400000, false],
  ['canvaskit/canvaskit.js.br', 40000, false],
  ['canvaskit/skwasm.js.br', 40000, false],
  ['flutter_bootstrap.js.br', 20000, false],
];

let fail = 0;
let seenWasm = 0;
for (const [rel, budget, required] of CHECKS) {
  const p = join(root, rel);
  if (!existsSync(p)) {
    if (required) {
      console.error(`  FAIL ${rel} — missing (run after precompress.mjs)`);
      fail = 1;
    } else {
      console.log(`  skip ${rel} — not present in this build`);
    }
    continue;
  }
  const size = statSync(p).size;
  if (rel.endsWith('.wasm.br')) seenWasm += 1;
  const over = size > budget;
  if (over) fail = 1;
  console.log(
    `  ${over ? 'FAIL' : 'ok  '} ${rel.padEnd(38)} ${String(size).padStart(9)} B  (budget ${budget.toLocaleString('en-US')} B)`,
  );
}

if (seenWasm === 0) {
  console.error('  FAIL no .wasm.br found under canvaskit/ — engine payload missing?');
  fail = 1;
}

if (fail !== 0) {
  console.error('BUNDLE SIZE CHECK FAILED — see above. Do not deploy a bundle over budget.');
  process.exit(1);
}
console.log('bundle size: every shipped file is under budget');
