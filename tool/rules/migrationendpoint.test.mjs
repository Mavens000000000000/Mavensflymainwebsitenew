/**
 * TEMPORARY cutover endpoint — POST /admin/migration/quotation-apply
 * (server/migration-runner.js, apply route B).
 *
 * What only the HTTP layer can prove:
 *   - the existing staff gate guards it (401 no/bad token, 403
 *     unverified email, 403 configured staffer without the
 *     dedicated `migration.apply` key; super admin + key holder pass);
 *   - dry-run (and apply-without-confirm) writes NOTHING;
 *   - apply + confirm lands tonight's REAL export exactly as the
 *     proven CLI path plans it (same doc count, Net PKR, counter
 *     seeds, gaps doc) and a second call is idempotent;
 *   - a numbering-gate FAIL (and a gateless export) is a 422 that
 *     writes nothing, in every mode;
 *   - malformed bodies are clean 400s, oversized is a clean 413;
 *   - a non-production project id refuses the write (422) while
 *     dry-run still answers;
 *   - existing routes are untouched by the pre-parser mount
 *     (/healthz 200, /admin/next-invoice-number still gated+working).
 *
 * Runs against mem-db (no emulator, no firebase-admin, NO real
 * Firestore): createApp takes db + auth as arguments, so the fake
 * auth resolves the bearer <redacted> to an email, exactly like
 * staffparity.test.mjs. Needs `express` resolvable from server/.
 *
 *   TZ=Asia/Karachi node tool/rules/migrationendpoint.test.mjs
 */
import { createRequire } from 'node:module';
import { existsSync, readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { memDb } from './mem-db.mjs';

const require = createRequire(new URL('../../server/index.js', import.meta.url));
const { createApp } = require('./app');

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const EXPORT_DIR = process.env.MIGRATION_EXPORT_DIR ||
  join(ROOT, '..', 'shadow-2026-11-30');
const ROUTE = '/admin/migration/quotation-apply';
const SUPER = 'm.mukhtar.ali445@gmail.com'; // in SUPER_ADMINS (app.js)

const log = { info: () => {}, warn: () => {}, error: () => {} };

let pass = 0, fail = 0;
const ok = (cond, name, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

// The bearer <redacted> IS the email in this rig; "bad" never verifies;
// an email starting "unverified+" verifies with email_verified false.
const fakeAuth = {
  verifyIdToken: async (token) => {
    if (!token || token === 'bad' || !token.includes('@')) {
      throw new Error('bad token');
    }
    return {
      email: token.replace(/^unverified\+/, ''),
      email_verified: !token.startsWith('unverified+'),
    };
  },
};

async function boot(db, migration = {}) {
  const app = createApp(db, { log, auth: fakeAuth, migration });
  const srv = await new Promise((r) => {
    const s = app.listen(0, '127.0.0.1', () => r(s));
  });
  return { srv, base: `http://127.0.0.1:${srv.address().port}` };
}

const post = (base, token, body, raw = false) => fetch(`${base}${ROUTE}`, {
  method: 'POST',
  headers: {
    ...(token ? { Authorization: `Bearer ${token}` } : {}),
    'Content-Type': 'application/json',
  },
  body: raw ? body : JSON.stringify(body),
});

const nonStaffCount = (db) =>
  [...db.store.keys()].filter((k) => !k.startsWith('staff/')).length;

const snapshot = (db) => {
  const entries = [...db.store.entries()]
    .sort(([a], [b]) => a.localeCompare(b));
  const tsKeys = ['updatedAt', 'at', 'builtAt', 'rateVersionAt'];
  return JSON.stringify(entries,
    (k, v) => (tsKeys.includes(k) ? undefined : v));
};

// Small synthetic fixtures (CSV text — exercises the csvToRows path).
const controlCsv = (issued, last) =>
  'Series,Year,Issued This Year,Next Number,Last Issued\n' +
  `,2026,${issued},${issued + 1},${last}\n`;
const centralCsv = (no) =>
  'Quotation No,Customer Name,Net PKR\n' +
  `${no},Ahmad Raza,1000\n`;
const smallFiles = (issued, last, no) => ({
  'QUOTATION NUMBER CONTROL': controlCsv(issued, last),
  'CENTRAL QUOTATION DATABASE': centralCsv(no),
});

/* ── 1. The gate ─────────────────────────────────────────────────── */

console.log('\n1. Auth gate (existing requireStaff, migration.apply)');

{
  const db = memDb();
  // permsConfigured: true — an UNCONFIGURED account passes every
  // staff gate by design (requireStaff's legacy clause); the denial
  // case must be a staffer whose permissions a human saved.
  await db.doc('staff/plain@mavensflytravel.com').set({
    enabled: true, role: 'staff', department: 'sales',
    permsConfigured: true, perms: { 'quotations.view': true },
  });
  await db.doc('staff/keyholder@mavensflytravel.com').set({
    enabled: true, role: 'staff', department: 'accounts',
    permsConfigured: true, perms: { 'migration.apply': true },
  });
  const { srv, base } = await boot(db);
  const dry = { files: smallFiles(1, 'MFLY-UMR-2026-0001', 'MFLY-UMR-2026-0001') };

  let r = await post(base, null, dry);
  ok(r.status === 401, 'no token -> 401', `got ${r.status}`);
  r = await post(base, 'bad', dry);
  ok(r.status === 401, 'bad token -> 401', `got ${r.status}`);
  r = await post(base, `unverified+${SUPER}`, dry);
  ok(r.status === 403, 'unverified email -> 403', `got ${r.status}`);
  r = await post(base, 'plain@mavensflytravel.com', dry);
  ok(r.status === 403, 'configured staff without migration.apply -> 403',
    `got ${r.status}`);
  ok(nonStaffCount(db) === 0, 'denied calls wrote nothing',
    `${nonStaffCount(db)} docs`);

  r = await post(base, 'keyholder@mavensflytravel.com', dry);
  ok(r.status === 200, 'staff WITH migration.apply passes the gate',
    `got ${r.status}`);
  r = await post(base, SUPER, dry);
  const body = await r.json();
  ok(r.status === 200 && body.mode === 'dry-run',
    'super admin passes; CSV fixture dry-runs', `got ${r.status}`);
  ok(body.summary?.gates?.length === 1 && body.summary.gates[0].ok === true,
    'CSV fixture gate PASSes through the endpoint',
    JSON.stringify(body.summary?.gates));
  ok(nonStaffCount(db) === 0, 'dry-run wrote nothing',
    `${nonStaffCount(db)} docs`);

  // Existing routes untouched by the pre-parser mount.
  const hz = await fetch(`${base}/healthz`);
  ok(hz.status === 200, 'GET /healthz still 200', `got ${hz.status}`);
  const inv = await fetch(`${base}/admin/next-invoice-number`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${SUPER}`,
      'Content-Type': 'application/json' },
    body: '{}',
  });
  const invBody = await inv.json().catch(() => ({}));
  ok(inv.status === 200 && /^MF-INV-\d{8}-\d{4}$/.test(invBody.number || ''),
    'existing /admin route still parses + answers (global 64kb parser intact)',
    `got ${inv.status} ${JSON.stringify(invBody)}`);
  srv.close();
}

/* ── 2. Malformed bodies + gate FAIL ─────────────────────────────── */

console.log('\n2. Malformed bodies, gate FAIL, gateless export');

{
  const db = memDb();
  const { srv, base } = await boot(db);

  let r = await post(base, SUPER, {});
  ok(r.status === 400, 'missing files -> 400', `got ${r.status}`);
  r = await post(base, SUPER, { files: {} });
  ok(r.status === 400, 'empty files -> 400', `got ${r.status}`);
  r = await post(base, SUPER, { files: 'nope' });
  ok(r.status === 400, 'files not an object -> 400', `got ${r.status}`);
  r = await post(base, SUPER, { files: { 'LINE ITEMS': '[{broken' } });
  ok(r.status === 400, 'broken JSON tab value -> 400', `got ${r.status}`);
  r = await post(base, SUPER, '{not json', true);
  ok(r.status === 400, 'invalid JSON body -> 400', `got ${r.status}`);

  // A quotation numbered BEYOND Issued makes present + gaps != Issued.
  const failFiles = smallFiles(1, 'MFLY-UMR-2026-0001', 'MFLY-UMR-2026-0002');
  r = await post(base, SUPER, { files: failFiles });
  let body = await r.json();
  ok(r.status === 422 && body.mode === 'refused',
    'gate FAIL dry-run -> 422', `got ${r.status}`);
  ok(typeof body.report === 'string' && body.report.includes('gate FAIL'),
    'gate FAIL returns the rendered report');
  r = await post(base, SUPER,
    { files: failFiles, apply: true, confirmProductionCutover: true });
  ok(r.status === 422, 'gate FAIL with both flags -> still 422',
    `got ${r.status}`);
  ok(nonStaffCount(db) === 0, 'gate FAIL wrote nothing',
    `${nonStaffCount(db)} docs`);

  // No QUOTATION NUMBER CONTROL at all -> no gates -> 422.
  r = await post(base, SUPER, {
    files: { 'CENTRAL QUOTATION DATABASE':
      centralCsv('MFLY-UMR-2026-0001') },
    apply: true, confirmProductionCutover: true,
  });
  body = await r.json();
  ok(r.status === 422 && /no numbering gates/.test(body.error || ''),
    'gateless export -> 422', `got ${r.status} ${body.error || ''}`);
  ok(nonStaffCount(db) === 0, 'gateless export wrote nothing',
    `${nonStaffCount(db)} docs`);
  srv.close();
}

/* ── 3. Oversized body + wrong project ───────────────────────────── */

console.log('\n3. Oversized body (413) + non-production project (422)');

{
  const db = memDb();
  const { srv, base } = await boot(db, { bodyLimit: '1mb' });
  const big = { files: { 'LINE ITEMS': 'x'.repeat(1200 * 1024) } };
  const r = await post(base, SUPER, big);
  ok(r.status === 413, 'body over the route limit -> 413',
    `got ${r.status}`);
  ok(nonStaffCount(db) === 0, 'oversized body wrote nothing',
    `${nonStaffCount(db)} docs`);
  srv.close();
}

{
  const db = memDb();
  const { srv, base } = await boot(db, { projectId: 'some-other-project' });
  const files = smallFiles(1, 'MFLY-UMR-2026-0001', 'MFLY-UMR-2026-0001');
  let r = await post(base, SUPER, { files });
  ok(r.status === 200, 'dry-run answers on a non-production project',
    `got ${r.status}`);
  r = await post(base, SUPER,
    { files, apply: true, confirmProductionCutover: true });
  const body = await r.json();
  ok(r.status === 422 && /not the production project/.test(body.error || ''),
    'apply on a non-production project -> 422',
    `got ${r.status} ${body.error || ''}`);
  ok(nonStaffCount(db) === 0, 'wrong-project apply wrote nothing',
    `${nonStaffCount(db)} docs`);
  srv.close();
}

/* ── 4. Tonight's real export ────────────────────────────────────── */

console.log('\n4. Real export (shadow-2026-11-30) — dry-run, apply, idempotency');

if (!existsSync(EXPORT_DIR)) {
  console.log(`  SKIP  real-export section — ${EXPORT_DIR} not found ` +
    '(set MIGRATION_EXPORT_DIR)');
} else {
  const files = {};
  for (const f of readdirSync(EXPORT_DIR)) {
    const m = f.match(/^(.+)\.(csv|json)$/i);
    if (!m) continue;
    files[m[1]] = readFileSync(join(EXPORT_DIR, f), 'utf8');
  }

  // The expected plan comes from the PROVEN CLI path (readExport +
  // buildMigration) on the same directory — the endpoint must
  // reproduce it exactly, whatever tonight's export holds. (The
  // export is a moving target: it was regenerated after the
  // migrateprod baseline was written — 3,731 -> 3,733 docs — so a
  // hardcoded count here would rot the same way.)
  const { readExport } = await import('../migrate/quotation-migrate-prod.mjs');
  const rootRequire = createRequire(import.meta.url);
  const { buildMigration } =
    rootRequire('../../functions/quotation-migrate.js');
  const expected = buildMigration(readExport(EXPORT_DIR), { now: new Date() });
  ok(expected.stats.totalDocs > 3000,
    'export is the real book (sanity floor, not an empty fixture)',
    String(expected.stats.totalDocs));

  const db = memDb();
  const { srv, base } = await boot(db);

  // Dry run: full plan, nothing written.
  let r = await post(base, SUPER, { files });
  let body = await r.json();
  ok(r.status === 200 && body.mode === 'dry-run',
    'real-export dry-run -> 200 dry-run', `got ${r.status}`);
  ok(body.summary?.totalDocs === expected.stats.totalDocs,
    'summary doc count matches the CLI plan',
    `${body.summary?.totalDocs} vs ${expected.stats.totalDocs}`);
  ok(body.summary?.netPkrSum === expected.stats.quotations.netPkrSum,
    'Net PKR sum matches the CLI plan',
    `${body.summary?.netPkrSum} vs ${expected.stats.quotations.netPkrSum}`);
  ok(body.summary?.gates?.length === 3 &&
     body.summary.gates.every((g) => g.ok),
    'all three numbering gates PASS', JSON.stringify(body.summary?.gates));
  ok(body.summary?.seeds?.['quotation-2026']?.issued ===
       expected.seeds['quotation-2026']?.issued &&
     body.summary?.seeds?.['booking-2026']?.issued ===
       expected.seeds['booking-2026']?.issued &&
     body.summary?.seeds?.['voucher-2026']?.issued ===
       expected.seeds['voucher-2026']?.issued,
    'counter seeds match the CLI plan',
    JSON.stringify(body.summary?.seeds));
  ok(typeof body.report === 'string' &&
     body.report.includes(`Documents in plan: ${expected.stats.totalDocs}`),
    'dry-run returns the rendered report');
  ok(nonStaffCount(db) === 0, 'real-export dry-run wrote nothing',
    `${nonStaffCount(db)} docs`);

  // apply without confirm: still a dry run.
  r = await post(base, SUPER, { files, apply: true });
  body = await r.json();
  ok(r.status === 200 && body.mode === 'dry-run',
    'apply without confirmProductionCutover -> dry-run',
    `got ${r.status} ${body.mode}`);
  ok(nonStaffCount(db) === 0, 'apply-without-confirm wrote nothing',
    `${nonStaffCount(db)} docs`);

  // Both flags: the full apply.
  r = await post(base, SUPER,
    { files, apply: true, confirmProductionCutover: true });
  body = await r.json();
  ok(r.status === 200 && body.mode === 'applied',
    'apply + confirm -> applied', `got ${r.status} ${body.mode}`);
  const writtenTotal = Object.values(body.applied?.written || {})
    .reduce((a, b) => a + b, 0);
  ok(writtenTotal === expected.stats.totalDocs,
    'every plan doc written', `${writtenTotal} vs ${expected.stats.totalDocs}`);
  ok(db.store.get('counters/quotation-2026')?.n ===
       expected.seeds['quotation-2026']?.issued,
    'quotation counter seeded from the plan',
    String(db.store.get('counters/quotation-2026')?.n));
  ok(db.store.get('counters/booking-2026')?.n ===
       expected.seeds['booking-2026']?.issued,
    'booking counter seeded from the plan',
    String(db.store.get('counters/booking-2026')?.n));
  ok(db.store.get('counters/voucher-2026')?.n ===
       expected.seeds['voucher-2026']?.issued,
    'voucher counter seeded from the plan',
    String(db.store.get('counters/voucher-2026')?.n));
  const gaps = db.store.get('settings/quotationNumberGaps');
  ok(!!gaps && Array.isArray(gaps.quotation) &&
     gaps.quotation.length === 15,
    'gaps doc written (15 quotation gaps)',
    gaps ? String(gaps.quotation?.length) : 'missing');
  ok(db.store.has('settings/quotationMigration'),
    'migration stamp written (settings/quotationMigration)');
  ok(body.report?.includes('APPLIED'),
    'applied response carries the applied report');

  // Second identical call: idempotent.
  const before = snapshot(db);
  r = await post(base, SUPER,
    { files, apply: true, confirmProductionCutover: true });
  body = await r.json();
  ok(r.status === 200 && body.mode === 'applied',
    'second apply -> applied again', `got ${r.status}`);
  ok(snapshot(db) === before,
    'second apply leaves the store identical (idempotent)');
  srv.close();
}

console.log(`\nmigrationendpoint: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
