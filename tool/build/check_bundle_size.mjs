#!/usr/bin/env node
// check_bundle_size.mjs — fail the build if the shipped web bundle grows
// past its budget. Regression guard for the Stage C bundle split.
//
// Run AFTER tool/build/precompress.mjs (it reads the .br files):
//   node tool/build/check_bundle_size.mjs [build/web] [--report]
// Exit 0 when every file is present and under budget, 1 otherwise
// (2 for an unknown option). --report adds one JSON line with both
// sizes (main.dart.js.br and the console part) for the batch notes.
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
import { existsSync, readFileSync, readdirSync, statSync } from 'node:fs';
import { join } from 'node:path';

const argv = process.argv.slice(2);
const unknown = argv.filter((a) => a.startsWith('--') && a !== '--report');
if (unknown.length > 0) {
  console.error(`unknown option ${unknown.join(' ')}; usage: check_bundle_size.mjs [build/web] [--report]`);
  process.exit(2);
}
const report = argv.includes('--report');
const root = argv.find((a) => !a.startsWith('--')) ?? 'build/web';

// [relative path, budget bytes, required?]
const CHECKS = [
  ['main.dart.js.br', 1050000, true],
  ['canvaskit/canvaskit.wasm.br', 2500000, false],
  ['canvaskit/chromium/canvaskit.wasm.br', 2500000, false],
  ['canvaskit/skwasm.wasm.br', 1400000, false],
  ['canvaskit/canvaskit.js.br', 40000, false],
  ['canvaskit/skwasm.js.br', 40000, false],
  ['flutter_bootstrap.js.br', 20000, false],
];

let fail = 0;
let seenWasm = 0;
let mainSize = null;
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
  if (rel === 'main.dart.js.br') mainSize = size;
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

// ── The console's own part (staff console at /admin) ──────────────────
//
// Owner decision D2-Q3 (a), approved 3 Dec 2026
// (docs/admin-redesign/console-decisions.json; PLAN.md §3.7 "Size"):
// the console's own deferred part has a size limit, starting at the
// brotli size measured on the base build (BL-baseline.md:39, 3 Dec 2026:
// main.dart.js_1.part.js, 1,875,002 B raw, 394,518 B brotli-11 written
// by precompress.mjs — the same .br files this script reads).
//
// The rule, in full:
//   - CONSOLE_PART_BASE is LOWERED to the measured size after each trim,
//     in the same commit, and never raised.
//   - CONSOLE_PART_ALLOWANCE is 0 except as recorded next to the
//     constant (S1: 1,160 B, PLAN-corrections B-S1-1, B-S1-9 and
//     B-S1-13; S2: 4,119 B, B-S2-4, and 358 B, B-S2-8). Only
//     batches 0.3 and 0.4 (the shared building blocks) may set it above
//     0, to at most 20,000 B, with a written reason next to it; the lead
//     let safety batch S1 use part of the owner's written allowance
//     early, raised only by S1's and S2's measured growth. After 0.4 it only
//     shrinks, and it is paid back (allowance 0 again, the part at or
//     below 394,518 B) by the end of the last screen batch; any batch
//     that ends above its limit is not done.
//   - main.dart.js.br keeps its own budget above (the first file every
//     visitor downloads; "trim, never raise").
//
// How the part is found (never by its number, which changes from build
// to build): main.dart.js carries dart2js's deferred-loading tables,
// `deferredLibraryParts` (each deferred import's load id -> the part
// indexes it loads) and `deferredPartUris` (index -> file name). The
// console is the deferred import `... admin_screen.dart' deferred as
// admin` (lib/core/routing/app_router.dart:13), so its load id is
// "admin". Of the parts "admin" loads, exactly one is loaded by no
// other deferred import: that is the console's own part. Parts it
// shares with the public pages are not the console's alone and are not
// counted. As a cross-check, BL's markers (the rail labels below, found
// only in that file on 3 Dec) must not sit together in a different part.
const CONSOLE_LOAD_ID = 'admin';
const CONSOLE_PART_BASE = 394518; // B, brotli; BL-baseline.md:39
// The toolchain that measured CONSOLE_PART_BASE (BL-baseline.md:9). CI
// (deploy.yml, subosito channel stable) and the Docker image
// (cirruslabs/flutter:stable) build with an UNPINNED stable Flutter, so a
// newer compiler alone can move this part's size. Before this limit reaches
// main, and whenever stable moves, build the base commit on the pipeline's
// toolchain and set the base from that measurement (with the date and
// version here); a failure on a different toolchain is first a toolchain
// question, then a growth question.
const CONSOLE_PART_BASE_TOOLCHAIN = 'Flutter 3.50.1 / Dart 3.14.0 (stable), local release build, 3 Dec 2026';
// D2-Q3: 0 B, except as recorded here; batches 0.3 and 0.4 may raise it,
// to <= 20,000 B, with a reason, and the lead let batch S1 use some early.
// 4 Dec 2026, batch S1 (quotation safety repairs: lists scroll, leave check,
// stored-draft hold, save result on every step, issued vouchers kept):
// +849 B measured (part 395,367 B brotli, Flutter 3.50.1 / Dart 3.14.0 local
// release build). PLAN-corrections B-S1-1.
// 4 Dec 2026, batch S1 review fixes (no leaving while a save runs, notices
// capped at a third of the builder's height, toast above the action bar,
// console dark theme for the leave dialog and the new buttons, full voucher
// number in the booking-row tooltip): +296 B measured (part 395,663 B
// brotli, same toolchain). PLAN-corrections B-S1-9.
// 4 Dec 2026, batch S1, G03-P1 under the owner's answer BF-01-now (the line
// "Saving these changes gives this quotation a new number." under Save
// quotation, words only): +15 B measured (part 395,678 B brotli, same
// toolchain). PLAN-corrections B-S1-13.
// 4 Dec 2026, batch S2 (booking and enquiry safety repairs: the shared
// interim number box and awaited write, service and cancel dialogs, Add
// booking's existing-booking notice, PDF open and download, cost-line
// confirmation, lead panel and inline fields, campaign filter and seed
// confirmation): +4,119 B measured (part 399,797 B brotli against 395,678 B
// for 5b02e42, both built here on the same toolchain). PLAN-corrections B-S2-4.
// 4 Dec 2026, batch S2 review fixes (the number box compares whole numbers
// digit for digit and reads hex, the stop line clears, the cancel dialog's
// spacing, Add booking's notice on three lines, "Cost removed.", the seed
// question's full list): +358 B measured (part 400,155 B brotli against
// 399,797 B for b34ca96, same toolchain). PLAN-corrections B-S2-8.
// Total 5,637 B of the owner's written allowance (D2-Q3 (a), at most
// 20,000 B across all batches), used early with the lead's leave; paid back
// by the end of the last screen batch.
const CONSOLE_PART_ALLOWANCE = 5637;
const CONSOLE_PART_MAX_ALLOWANCE = 20000;
const CONSOLE_PART_LIMIT = CONSOLE_PART_BASE + CONSOLE_PART_ALLOWANCE;
const CONSOLE_MARKERS = ['Procurement Desk', 'Chart of Accounts', 'Booking CRM'];

/// Finds the console's own deferred part from main.dart.js's tables.
/// Returns { uri, index, loads } or { error }.
function findConsolePart(dir) {
  const mainJs = join(dir, 'main.dart.js');
  if (!existsSync(mainJs)) return { error: 'main.dart.js is missing, so the console part cannot be identified' };
  const src = readFileSync(mainJs, 'utf8');
  const libTables = [...src.matchAll(/deferredLibraryParts\s*:\s*\{([^{}]*)\}/g)];
  const uriTables = [...src.matchAll(/deferredPartUris\s*:\s*\[([^\[\]]*)\]/g)];
  if (libTables.length !== 1 || uriTables.length !== 1) {
    return {
      error: `expected one deferredLibraryParts and one deferredPartUris table in main.dart.js, found ${libTables.length} and ${uriTables.length} (was the build made without deferred loading, or did dart2js change its output?)`,
    };
  }
  const libs = {};
  for (const m of libTables[0][1].matchAll(/(?:"([^"]+)"|'([^']+)'|([A-Za-z_$][\w$]*))\s*:\s*\[([\d,\s]*)\]/g)) {
    libs[m[1] ?? m[2] ?? m[3]] = m[4].split(',').map((x) => x.trim()).filter(Boolean).map(Number);
  }
  const uris = [...uriTables[0][1].matchAll(/"([^"]*)"|'([^']*)'/g)].map((m) => m[1] ?? m[2]);
  const loads = libs[CONSOLE_LOAD_ID];
  if (!loads) {
    return {
      error: `no deferred library "${CONSOLE_LOAD_ID}" in main.dart.js (found: ${Object.keys(libs).join(', ') || 'none'}); is the console still imported "deferred as ${CONSOLE_LOAD_ID}" in lib/core/routing/app_router.dart?`,
    };
  }
  const users = new Map();
  for (const [lib, parts] of Object.entries(libs)) {
    for (const i of parts) users.set(i, (users.get(i) ?? 0) + 1);
  }
  const own = loads.filter((i) => users.get(i) === 1);
  if (own.length !== 1) {
    return {
      error: `expected exactly one part loaded only by "${CONSOLE_LOAD_ID}", found ${own.length} (${own.map((i) => uris[i]).join(', ') || 'none'})`,
    };
  }
  const uri = uris[own[0]];
  if (!uri || !/^[\w.-]+\.part\.js$/.test(uri) || !existsSync(join(dir, uri))) {
    return { error: `the console part's file name "${uri}" (index ${own[0]}) is not a .part.js file in ${dir}` };
  }
  return { uri, index: own[0], loads: loads.map((i) => uris[i]) };
}

let consoleSize = null;
let consoleUri = null;
const consolePart = findConsolePart(root);
if (CONSOLE_PART_ALLOWANCE < 0 || CONSOLE_PART_ALLOWANCE > CONSOLE_PART_MAX_ALLOWANCE) {
  console.error(
    `  FAIL console part allowance ${CONSOLE_PART_ALLOWANCE.toLocaleString('en-US')} B is outside 0..${CONSOLE_PART_MAX_ALLOWANCE.toLocaleString('en-US')} B (D2-Q3 (a))`,
  );
  fail = 1;
}
if (consolePart.error) {
  console.error(`  FAIL console part — ${consolePart.error}`);
  fail = 1;
} else {
  consoleUri = consolePart.uri;
  const rel = `${consolePart.uri}.br`;
  const p = join(root, rel);
  // Cross-check with BL's way of finding it: the part files that hold all
  // the markers. None (labels renamed) is fine; a different file is not.
  const marked = readdirSync(root)
    .filter((f) => /^main\.dart\.js_\d+\.part\.js$/.test(f))
    .filter((f) => {
      const text = readFileSync(join(root, f), 'utf8');
      return CONSOLE_MARKERS.every((m) => text.includes(m));
    });
  if (marked.length > 0 && !(marked.length === 1 && marked[0] === consolePart.uri)) {
    console.error(
      `  FAIL console part — the deferred tables name ${consolePart.uri}, but the console's rail labels (${CONSOLE_MARKERS.join(', ')}) sit in ${marked.join(', ')}; find out why before trusting either`,
    );
    fail = 1;
  } else if (!existsSync(p)) {
    console.error(`  FAIL console part ${rel} — missing (run after precompress.mjs)`);
    fail = 1;
  } else {
    consoleSize = statSync(p).size;
    const over = consoleSize > CONSOLE_PART_LIMIT;
    const line =
      `  ${over ? 'FAIL' : 'ok  '} ${`console part ${rel}`.padEnd(38)} ${String(consoleSize).padStart(9)} B  ` +
      `(limit ${CONSOLE_PART_LIMIT.toLocaleString('en-US')} B = base ${CONSOLE_PART_BASE.toLocaleString('en-US')} + allowance ${CONSOLE_PART_ALLOWANCE.toLocaleString('en-US')})`;
    if (over) {
      fail = 1;
      console.error(line);
      console.error(
        `       The console's own part is ${(consoleSize - CONSOLE_PART_LIMIT).toLocaleString('en-US')} B over its limit. ` +
          'It may not grow (owner decision D2-Q3 (a), 3 Dec 2026): delete before adding, or trim. ' +
          'Only batches 0.3 and 0.4 may set an allowance (at most 20,000 B, with a written reason in this file). ' +
          `The base was measured with ${CONSOLE_PART_BASE_TOOLCHAIN}; if this build used another Flutter, ` +
          'build the base commit with it first to tell compiler drift from growth.',
      );
    } else {
      console.log(line);
      if (marked.length === 0) {
        console.log(`       note: none of the part files holds all of ${CONSOLE_MARKERS.join(', ')} (labels renamed?); found by the deferred tables only`);
      }
      if (consoleSize < CONSOLE_PART_BASE) {
        console.log(
          `       note: ${(CONSOLE_PART_BASE - consoleSize).toLocaleString('en-US')} B under the base; after a trim, lower CONSOLE_PART_BASE to ${consoleSize} in the same commit (D2-Q3)`,
        );
      }
    }
  }
}

const fmt = (n) => (n === null ? 'n/a' : `${n.toLocaleString('en-US')} B`);
console.log(
  `sizes: main.dart.js.br ${fmt(mainSize)} (budget ${CHECKS[0][1].toLocaleString('en-US')} B); ` +
    `console part ${consoleUri ?? 'not identified'} ${fmt(consoleSize)} brotli (limit ${CONSOLE_PART_LIMIT.toLocaleString('en-US')} B)`,
);
if (report) {
  console.log(
    `BUNDLE_SIZES ${JSON.stringify({
      main_dart_js_br: mainSize,
      main_budget: CHECKS[0][1],
      console_part: consoleUri,
      console_part_br: consoleSize,
      console_part_base: CONSOLE_PART_BASE,
      console_part_base_toolchain: CONSOLE_PART_BASE_TOOLCHAIN,
      console_part_allowance: CONSOLE_PART_ALLOWANCE,
      console_part_limit: CONSOLE_PART_LIMIT,
      console_loads: consolePart.loads ?? null,
    })}`,
  );
}

if (fail !== 0) {
  console.error('BUNDLE SIZE CHECK FAILED — see above. Do not deploy a bundle over budget.');
  process.exit(1);
}
console.log('bundle size: every shipped file is under budget');
