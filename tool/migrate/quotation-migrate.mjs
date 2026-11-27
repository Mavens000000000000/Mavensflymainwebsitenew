/**
 * MavensFLY quotation migration — sheet EXPORT -> web-native
 * Firestore (PLAN.md §3, Phase A Batch 5).
 *
 * ── WHAT IT DOES ────────────────────────────────────────────────────────
 *
 * Reads a directory of per-tab export files ("CENTRAL QUOTATION
 * DATABASE.csv", "LINE ITEMS.csv", … — CSV or JSON, S1 headers),
 * transforms them into the native shapes (functions/
 * quotation-migrate.js), and writes a dry-run report. It NEVER
 * connects to the live sheet (owner directive 2026-11-26: no sheet
 * integration; the migration is a one-time copy at cutover).
 *
 * ── SAFETY ──────────────────────────────────────────────────────────────
 *
 * DRY RUN unless --apply is given. --apply writes ONLY to a test
 * namespace: it requires --target <project> AND
 * --confirm-test-namespace, and hard-refuses the production project
 * (assertTestTarget). The dry run needs no credentials and no
 * firebase-admin — it only reads files.
 *
 * ── HOW TO RUN ──────────────────────────────────────────────────────────
 *
 *   node tool/migrate/quotation-migrate.mjs --export <dir>          # dry run
 *   node tool/migrate/quotation-migrate.mjs --export <dir> \
 *     --apply --target <test-project> --confirm-test-namespace      # write
 *
 * Against the emulator:
 *
 *   FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 \
 *   node tool/migrate/quotation-migrate.mjs --export <dir> \
 *     --apply --target emulator --confirm-test-namespace
 *
 * --apply needs the server's dependencies (cd server && npm ci).
 * It is NOT run by anything automatically, and nothing in this repo
 * calls it. The owner runs it, once per phase, after reading the
 * dry-run report.
 */
import { createRequire } from 'node:module';
import { readFileSync, writeFileSync, existsSync, readdirSync } from 'node:fs';
import { join } from 'node:path';

const require = createRequire(import.meta.url);
const {
  KNOWN_TABS, csvToRows, buildMigration, applyMigration,
  assertTestTarget, renderReport,
} = require('../../functions/quotation-migrate.js');

const args = process.argv.slice(2);
const argVal = (name) => {
  const i = args.indexOf(name);
  return i >= 0 ? args[i + 1] : undefined;
};
const APPLY = args.includes('--apply');
const CONFIRMED = args.includes('--confirm-test-namespace');
const exportDir = argVal('--export');
const target = argVal('--target');
const reportPath = argVal('--report');

if (!exportDir) {
  console.error('Usage: node tool/migrate/quotation-migrate.mjs ' +
    '--export <dir> [--report <file>] ' +
    '[--apply --target <test-project> --confirm-test-namespace]');
  process.exit(2);
}
if (!existsSync(exportDir)) {
  console.error(`Export directory not found: ${exportDir}`);
  process.exit(2);
}

/* ── Read the export (files only — never a live sheet) ─────────── */
const files = readdirSync(exportDir);
const tabs = {};
const fileFor = (tab) => files.find((f) =>
  f.toLowerCase() === `${tab.toLowerCase()}.csv` ||
  f.toLowerCase() === `${tab.toLowerCase()}.json`);
for (const tab of KNOWN_TABS) {
  const f = fileFor(tab);
  if (!f) continue;
  const raw = readFileSync(join(exportDir, f), 'utf8');
  if (f.toLowerCase().endsWith('.json')) {
    const parsed = JSON.parse(raw);
    tabs[tab] = Array.isArray(parsed) ? parsed : (parsed.rows || []);
  } else {
    tabs[tab] = csvToRows(raw).rows;
  }
}
// Any other tab file present is inventoried (not imported) so the
// report can name it — the engine only transforms KNOWN_TABS.
for (const f of files) {
  const m = f.match(/^(.+)\.(csv|json)$/i);
  if (!m) continue;
  const tab = m[1].toUpperCase();
  if (tabs[tab] !== undefined) continue;
  const raw = readFileSync(join(exportDir, f), 'utf8');
  try {
    tabs[tab] = f.toLowerCase().endsWith('.json')
      ? (JSON.parse(raw).rows || JSON.parse(raw) || [])
      : csvToRows(raw).rows;
  } catch { tabs[tab] = []; }
}

const plan = buildMigration(tabs, { now: new Date() });

/* ── Dry run (default): report only, write nothing ─────────────── */
if (!APPLY) {
  const report = renderReport(plan);
  const out = reportPath || join(exportDir, 'MIGRATION-REPORT.md');
  writeFileSync(out, report);
  console.log(report);
  console.log(`\nDry-run report written to ${out}`);
  console.log('Nothing was written anywhere. Re-run with --apply ' +
    '--target <test-project> --confirm-test-namespace to write to a ' +
    'TEST namespace.');
  process.exit(0);
}

/* ── Apply: test namespace only, hard-refused otherwise ────────── */
if (!CONFIRMED) {
  console.error('Refused: --apply requires --confirm-test-namespace.');
  process.exit(2);
}
const guard = assertTestTarget(target, process.env);
if (!guard.ok) {
  console.error(`Refused: ${guard.reason}`);
  process.exit(2);
}

let admin;
try {
  const serverRequire = createRequire(
    new URL('../../server/package.json', import.meta.url));
  admin = serverRequire('firebase-admin');
} catch (e) {
  console.error('Cannot load firebase-admin (run `cd server && npm ci` ' +
    `first): ${String((e && e.message) || e).slice(0, 200)}`);
  process.exit(2);
}
admin.initializeApp({ projectId: target });
const db = admin.firestore();

const applied = await applyMigration(db, plan, { now: new Date() });
const report = renderReport(plan, { applied });
const out = reportPath || join(exportDir, 'MIGRATION-REPORT.md');
writeFileSync(out, report);
console.log(report);
console.log(`\nApplied to TEST namespace "${target}". Report: ${out}`);
