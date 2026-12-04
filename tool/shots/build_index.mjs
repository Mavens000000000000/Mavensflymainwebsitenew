#!/usr/bin/env node
/**
 * Picture index and 222-rule checker for the console screenshots
 * (batch 0.1, plan step S10; plan section 6 for names and fields).
 *
 * Reads the two camera manifests of one set,
 *
 *   docs/admin-redesign/screenshots/<set>/manifest-route-a.json
 *       (tool/shots/admin_console_shot_test.dart: routes A and A-composed)
 *   docs/admin-redesign/screenshots/<set>/manifest-route-c.json
 *       (tool/shots/admin_console_browser.mjs: route C, local emulators)
 *
 * checks them against the PNG files on disk, and writes
 *
 *   <set>/index.json   one row per picture (plan section 6.2)
 *   <set>/INDEX.md     the same for people: one table per section
 *
 * Light: it reads JSON and PNG files and hashes them. No Flutter, no
 * browser, no emulator, no network.
 *
 *   node tool/shots/build_index.mjs --set before
 *   node tool/shots/build_index.mjs --set after-0.1 --compare before
 *
 * Options:
 *   --set <before|after-<batch>|scratch>  the set (scratch = build/shots/admin)
 *   --dir <path>               read and write this folder instead of the set's
 *   --compare <set>            compare sha256 with that set's index.json (the
 *                              sibling folder): every picture must equal its
 *                              twin, except 01-dashboard (greeting by the hour)
 *   --allow-date-change        with --compare: accept other differences as the
 *                              top-bar date exception when the two runs started
 *                              on different days (reported by name)
 *   --no-write                 check only; write nothing
 *
 * The set passes (exit 0) only when all of these hold (plan S10):
 *   (a) the 222 rule: each of the 37 sections has its 3 counted states at
 *       both widths (1440x900 and 390x844) in light, without reduced motion.
 *       The counted states are empty, loading and error-connection; for
 *       37-settings (route C) they are empty, populated and connection-lost.
 *       Missing sections are listed in totals.rule_222.missing as
 *       "<nn>-<slug>" (the emulator fallback, plan 10.2, gives
 *       ["37-settings"]).
 *   (b) no row has threw: true.
 *   (c) route C attempted no live host (verdict.live_attempts 0, and no
 *       live host among the rows' blocked_hosts).
 *   (d) every PNG under the set's folders is in the index, and every index
 *       row has its file.
 * and the files are what the manifests say they are (name grammar, pixel
 * size 1440x900 @1x or 390x844 @2x plus any SAMPLE band, lossless PNG,
 * sha256). It also reports dark, reduced-motion and populated coverage.
 * With --compare, (a) and (c) are reported but do not gate; the hash
 * comparison does.
 *
 * Exit: 0 pass; 1 a check failed (the index is still written, so the gaps
 * can be read); 2 bad arguments or unreadable input (nothing written).
 */
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const REPO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');

// ── The plan's vocabulary (section 6.1) ───────────────────────────────

/** The 37 sections in live rail order for a super admin (plan 6.1). */
const SECTIONS = [
  [1, 'dashboard', 'Dashboard'],
  [2, 'quotations', 'Quotations'],
  [3, 'leads-and-crm', 'Leads & CRM'],
  [4, 'crm-insights', 'CRM Insights'],
  [5, 'booking-crm', 'Booking CRM'],
  [6, 'marketing-pages', 'Marketing Pages'],
  [7, 'google-sheets', 'Google Sheets'],
  [8, 'invoices-and-receipts', 'Invoices & Receipts'],
  [9, 'packages-and-services', 'Packages & Services'],
  [10, 'group-tickets', 'Group Tickets'],
  [11, 'services-and-rates', 'Services & Rates'],
  [12, 'visas', 'Visas'],
  [13, 'procurement-desk', 'Procurement Desk'],
  [14, 'finance-dashboard', 'Finance Dashboard'],
  [15, 'chart-of-accounts', 'Chart of Accounts'],
  [16, 'journal-entry', 'Journal Entry'],
  [17, 'bank-reconciliation', 'Bank Reconciliation'],
  [18, 'customers', 'Customers'],
  [19, 'vendors', 'Vendors'],
  [20, 'statements', 'Statements'],
  [21, 'posting-center', 'Posting Center'],
  [22, 'vouchers', 'Vouchers'],
  [23, 'bank-and-cash', 'Bank & Cash'],
  [24, 'file-costing', 'File Costing'],
  [25, 'service-costing', 'Service Costing'],
  [26, 'reports-and-statements', 'Reports & Statements'],
  [27, 'tax-and-charges', 'Tax & Charges'],
  [28, 'document-branding', 'Document Branding'],
  [29, 'finance-users', 'Finance Users'],
  [30, 'website-content', 'Website Content'],
  [31, 'user-management', 'User Management'],
  [32, 'whatsapp-templates', 'WhatsApp Templates'],
  [33, 'vendor-wa-templates', 'Vendor WA Templates'],
  [34, 'twilio-whatsapp-setup', 'Twilio / WhatsApp Setup'],
  [35, 'email-and-ai-setup', 'Email & AI Setup'],
  [36, 'system-logs', 'System Logs'],
  [37, 'settings', 'Settings'],
].map(([nn, slug, label]) => ({ nn, slug, label, id: `${pad2(nn)}-${slug}` }));
const SHELL = { nn: 0, slug: 'shell', label: 'Shell', id: '00-shell' };
const BY_NN = new Map([[0, SHELL], ...SECTIONS.map((s) => [s.nn, s])]);

/** Logical viewports and their pixel ratio (decision Q4: 1440x900 @1x, 390x844 @2x). */
const VIEWPORTS = { '1440x900': { w: 1440, h: 900, dpr: 1 }, '390x844': { w: 390, h: 844, dpr: 2 } };
const WIDTHS = ['1440x900', '390x844'];
const THEMES = ['light', 'dark'];
const BAND_LOGICAL_PX = 28; // plan 2.4: SAMPLE band below the frame, per line

const STATES = [
  'empty', 'loading', 'error-connection', 'error-no-access', 'populated',
  'form', 'checking', 'could-not-check', 'awaiting-access', 'stub-ok', 'stub-down',
  'connection-lost', 'no-services', 'routed', 'none',
];
const SURFACES = [
  'detail', 'documents', 'routing', 'diagnostics', 'send', 'approve', 'vendor-sheet',
  'sign-in', 'lockout', 'drawer', 'rail-collapsed', 'notifications',
];
const ROUTES = ['A', 'A-composed', 'C'];

/** The 222 rule's counted states (plan S10 (a); GR:552; D3-Q2). */
const COUNTED_STATES = ['empty', 'loading', 'error-connection'];
const COUNTED_STATES_BY_SECTION = { 37: ['empty', 'populated', 'connection-lost'] };
const countedStatesOf = (nn) => COUNTED_STATES_BY_SECTION[nn] ?? COUNTED_STATES;

/**
 * Captions for pictures with a caveat (decision Q8: each captioned and
 * marked in the index). Route C writes its own caption into the row;
 * these fill in when a row has the note but no caption.
 */
const CAVEATS = {
  'A-composed':
    'Composed frame: the real rail, top bar and Quotations module, fed by a test adapter (in the live shell Quotations always uses the live adapter)',
  'rules-variant': 'Reachable only with a rules change: emulator-only rules variant (G01-S11)',
  'resize-fallback': 'Reached by resizing from 1440; a phone cannot reach it today (G05-P9)',
  'stub-ok': 'Health answers come from a local SAMPLE stub, not the real API',
  'stub-down': 'Health answers come from a local SAMPLE stub, not the real API',
};

/** What route C photographs (plan 0 item 5; D3-Q3), for the emulator fallback. */
const ROUTE_C_SURFACES = [
  '37-settings', '05-booking-crm.detail', '03-leads-and-crm.detail', '03-leads-and-crm.documents',
  '06-marketing-pages.routing', '13-procurement-desk.diagnostics', '13-procurement-desk.send',
  '13-procurement-desk.approve', '13-procurement-desk.vendor-sheet', '00-shell.lockout', '00-shell.sign-in',
];

/**
 * Hosts that must never be attempted (as tool/shots/browser/guard.mjs
 * classifies them). Wider than plan S9's list: every Google or Firebase
 * host that can act for the project counts, except the expected font hosts.
 */
const LIVE_HOSTS = [
  /(^|\.)googleapis\.com$/i, /(^|\.)firebaseapp\.com$/i, /(^|\.)web\.app$/i,
  /mavensflytravel\.com$/i, /(^|\.)firebaseio\.com$/i,
  /(^|\.)google\.com$/i, /(^|\.)appspot\.com$/i, /(^|\.)firebasestorage\.app$/i,
  /(^|\.)run\.app$/i, /(^|\.)cloudfunctions\.net$/i, /^www\.gstatic\.com$/i,
];
const isLiveHost = (h) => h !== 'fonts.googleapis.com' && LIVE_HOSTS.some((re) => re.test(h));

/** GR section 4.2's cautions for the 17 legacy pictures at the set's root. */
function legacyCaution(name) {
  if (name.startsWith('redesign-')) {
    return 'GR 4.2: rendered with setSurfaceSize only (layout narrower than the canvas); some show the error state, not empty. Unreliable as a picture of today.';
  }
  if (name.startsWith('console-booking-')) {
    return 'GR 4.2: a mock screen built from the kit with invented rows, not the real Booking CRM.';
  }
  if (name.startsWith('phase1-')) {
    return 'GR 4.2: a true 1440x900 render of a real screen with a fake adapter (test golden copy).';
  }
  return 'GR 4.2: legacy test golden copy; not taken by the console camera.';
}

// ── Small helpers ─────────────────────────────────────────────────────

function pad2(n) {
  return String(n).padStart(2, '0');
}

function fail2(msg) {
  console.error(`build_index: ${msg}`);
  process.exit(2);
}

function parseArgs(argv) {
  const a = { set: null, dir: null, compare: null, allowDateChange: false, write: true };
  for (let i = 0; i < argv.length; i++) {
    const k = argv[i];
    const next = () => {
      const v = argv[++i];
      if (v === undefined || v.startsWith('--')) fail2(`${k} needs a value`);
      return v;
    };
    if (k === '--set') a.set = next();
    else if (k === '--dir') a.dir = next();
    else if (k === '--compare') a.compare = next();
    else if (k === '--allow-date-change') a.allowDateChange = true;
    else if (k === '--no-write') a.write = false;
    else fail2(`unknown option ${k}`);
  }
  if (!a.set) fail2('--set is required (before, after-<batch> or scratch)');
  const setRe = /^(before|scratch|after-[A-Za-z0-9._-]+)$/;
  if (!setRe.test(a.set)) fail2(`--set must be before, scratch or after-<batch>; got ${a.set}`);
  if (a.compare && !setRe.test(a.compare)) fail2(`--compare must name a set; got ${a.compare}`);
  if (a.allowDateChange && !a.compare) fail2('--allow-date-change only goes with --compare');
  return a;
}

function setDir(set) {
  return set === 'scratch'
    ? path.join(REPO, 'build/shots/admin')
    : path.join(REPO, 'docs/admin-redesign/screenshots', set);
}

function readJson(file) {
  try {
    return JSON.parse(fs.readFileSync(file, 'utf8'));
  } catch (e) {
    fail2(`cannot read ${path.relative(REPO, file)}: ${e.message}`);
  }
  return null;
}

const sha256 = (buf) => crypto.createHash('sha256').update(buf).digest('hex');

/** PNG signature and IHDR: width, height, bit depth, colour type. */
function pngInfo(buf) {
  const sig = '89504e470d0a1a0a';
  if (buf.length < 33 || buf.subarray(0, 8).toString('hex') !== sig || buf.subarray(12, 16).toString() !== 'IHDR') {
    return null;
  }
  return { w: buf.readUInt32BE(16), h: buf.readUInt32BE(20), bitDepth: buf[24], colourType: buf[25] };
}

function* walkPng(dir, rel = '') {
  if (!fs.existsSync(dir)) return;
  for (const e of fs.readdirSync(dir, { withFileTypes: true }).sort((x, y) => x.name.localeCompare(y.name))) {
    const r = rel ? `${rel}/${e.name}` : e.name;
    if (e.isDirectory()) yield* walkPng(path.join(dir, e.name), r);
    else if (e.isFile() && e.name.toLowerCase().endsWith('.png')) yield r;
  }
}

const FOLDER_RE = /^(1440x900|390x844)-(light|dark)(-reduced-motion)?$/;
const NAME_RE = /^(\d{2})-(.+?)(?:\.([a-z-]+))?--([a-z-]+)\.png$/;

/** What a file name says (plan 6.1), or { error }. */
function parseName(file) {
  const parts = file.split('/');
  if (parts.length !== 2) return { error: 'not <folder>/<name>.png' };
  const f = FOLDER_RE.exec(parts[0]);
  if (!f) return { error: `folder "${parts[0]}" is not <WxH>-<light|dark>[-reduced-motion]` };
  const n = NAME_RE.exec(parts[1]);
  if (!n) return { error: `name "${parts[1]}" is not <nn>-<slug>[.<surface>]--<state>.png` };
  const nn = Number(n[1]);
  const sec = BY_NN.get(nn);
  if (!sec) return { error: `section ${n[1]} is not 00-37` };
  if (sec.slug !== n[2]) return { error: `section ${n[1]} is "${sec.slug}", the name says "${n[2]}"` };
  if (n[3] && !SURFACES.includes(n[3])) return { error: `surface "${n[3]}" is not one of the plan's` };
  if (!STATES.includes(n[4])) return { error: `state "${n[4]}" is not one of the plan's` };
  return {
    viewport: f[1], theme: f[2], reducedMotion: !!f[3], section: nn, slug: sec.slug, label: sec.label,
    surface: n[3] ?? null, state: n[4],
  };
}

/** Cross-check the table above with the camera's own (tool/shots/admin/sections.dart), if present. */
function checkSectionsTable(problems) {
  const file = path.join(REPO, 'tool/shots/admin/sections.dart');
  if (!fs.existsSync(file)) return 'sections.dart not found; table not cross-checked';
  const src = fs.readFileSync(file, 'utf8');
  const re = /nn:\s*(\d+),\s*label:\s*(?:'((?:[^'\\]|\\.)*)'|"([^"]*)"),\s*slug:\s*'([^']+)'/g;
  const found = [...src.matchAll(re)].map((m) => ({ nn: Number(m[1]), label: m[2] ?? m[3], slug: m[4] }));
  if (found.length === 0) return 'sections.dart has no rows this reader understands; table not cross-checked';
  const theirs = found.map((r) => `${pad2(r.nn)}-${r.slug}`).join(' ');
  const ours = SECTIONS.map((s) => s.id).join(' ');
  if (theirs !== ours) problems.push(`integrity: the 37-section table here differs from tool/shots/admin/sections.dart`);
  return `cross-checked with sections.dart (${found.length} rows)`;
}

// ── Build ─────────────────────────────────────────────────────────────

function main() {
  const args = parseArgs(process.argv.slice(2));
  const dir = args.dir ? path.resolve(args.dir) : setDir(args.set);
  if (!fs.existsSync(dir)) fail2(`no folder ${dir}`);
  const relDir = path.relative(REPO, dir) || '.';

  const problems = []; // each starts with the check it fails: a, b, c, d, integrity or compare
  const notes = [];

  const aPath = path.join(dir, 'manifest-route-a.json');
  const cPath = path.join(dir, 'manifest-route-c.json');
  if (!fs.existsSync(aPath)) fail2(`no ${path.relative(REPO, aPath)}: run the offline camera first (plan S4)`);
  const ma = readJson(aPath);
  const mc = fs.existsSync(cPath) ? readJson(cPath) : null;
  if (!Array.isArray(ma.pictures)) fail2('manifest-route-a.json has no pictures array');
  if (mc && !Array.isArray(mc.pictures)) fail2('manifest-route-c.json has no pictures array');

  notes.push(checkSectionsTable(problems));

  // Rows from both manifests, checked against their file names and files.
  const rows = [];
  const seen = new Map();
  const ingest = (manifest, source) => {
    for (const r of manifest.pictures) {
      const file = String(r.file ?? '');
      if (seen.has(file)) {
        problems.push(`integrity: ${file} is listed twice (${seen.get(file)} and ${source})`);
        continue;
      }
      seen.set(file, source);
      const p = parseName(file);
      if (p.error) {
        problems.push(`integrity: ${file || '(row without file)'} (${source}): ${p.error}`);
        continue;
      }
      const route = r.route ?? (source === 'route C' ? 'C' : null);
      if (!ROUTES.includes(route)) problems.push(`integrity: ${file}: route "${route}" is not A, A-composed or C`);
      if (source === 'route C' && route !== 'C') problems.push(`integrity: ${file}: route C manifest row says route ${route}`);
      if (source === 'route A' && route === 'C') problems.push(`integrity: ${file}: route A manifest row says route C`);
      // The row must agree with its own name.
      const vp = VIEWPORTS[p.viewport];
      const disagree = [];
      if (r.section !== undefined && Number(r.section) !== p.section) disagree.push('section');
      if (r.slug !== undefined && r.slug !== p.slug) disagree.push('slug');
      if (r.surface !== undefined && (r.surface ?? null) !== p.surface) disagree.push('surface');
      if (r.state !== undefined && r.state !== p.state) disagree.push('state');
      if (r.theme !== undefined && r.theme !== p.theme) disagree.push('theme');
      if (r.reducedMotion !== undefined && !!r.reducedMotion !== p.reducedMotion) disagree.push('reducedMotion');
      if (r.viewport !== undefined && r.viewport !== p.viewport) disagree.push('viewport');
      if (r.width !== undefined && Number(r.width) !== vp.w) disagree.push('width');
      if (r.dpr !== undefined && Number(r.dpr) !== vp.dpr) disagree.push(`dpr (${r.dpr}, Q4 wants ${vp.dpr})`);
      if (disagree.length) problems.push(`integrity: ${file}: the row disagrees with its file name on ${disagree.join(', ')}`);

      const rowNotes = Array.isArray(r.notes) ? [...r.notes] : r.notes ? [String(r.notes)] : [];
      if (route === 'A-composed' && !rowNotes.includes('composed')) rowNotes.unshift('composed');
      const caveats = [
        ...(route === 'A-composed' ? ['A-composed'] : []),
        ...rowNotes.filter((n) => n in CAVEATS),
      ];
      const caption = r.caption || (caveats.length ? [...new Set(caveats.map((c) => CAVEATS[c]))].join(' · ') : null);
      const sec = BY_NN.get(p.section);
      const counted =
        p.section >= 1 && p.surface === null && p.theme === 'light' && !p.reducedMotion &&
        countedStatesOf(p.section).includes(p.state);
      if (typeof r.counts_for_222 === 'boolean' && r.counts_for_222 !== counted && !r.threw) {
        notes.push(`${file}: the manifest says counts_for_222 ${r.counts_for_222}; the index says ${counted}`);
      }
      rows.push({
        file,
        route,
        section: p.section,
        label: r.label ?? sec.label,
        slug: p.slug,
        surface: p.surface,
        width: vp.w,
        viewport: p.viewport,
        pixels: null,
        dpr: vp.dpr,
        theme: p.theme,
        reducedMotion: p.reducedMotion,
        state: p.state,
        counts_for_222: counted && !r.threw,
        data: r.data ?? 'none',
        overrides: Array.isArray(r.overrides) ? r.overrides : [],
        identical_to: [],
        overflows: r.overflows ?? null,
        // Every phase of the shot (route A): an overflow of the 390 top bar
        // is reported once, while the Dashboard is still mounted.
        ...(typeof r.overflows_total === 'number' ? { overflows_total: r.overflows_total } : {}),
        ...(typeof r.taken === 'string' ? { taken: r.taken } : {}),
        ...(r.last_attempt_failed ? { last_attempt_failed: r.last_attempt_failed } : {}),
        threw: !!r.threw,
        notes: rowNotes,
        caveats,
        caption,
        ...(route === 'C' ? { blocked_hosts: Array.isArray(r.blocked_hosts) ? r.blocked_hosts : [] } : {}),
        ...(r.reached && r.reached !== 'normal' ? { reached: r.reached } : {}),
        sha256: null,
        _manifestSha: r.sha256 ?? null,
        _manifestPixels: r.pixels ?? null,
        _bandPx: typeof r.band_px === 'number' ? r.band_px : null,
      });
    }
  };
  ingest(ma, 'route A');
  if (mc) ingest(mc, 'route C');

  // Files: hash, size, lossless PNG, SAMPLE band.
  for (const row of rows) {
    const abs = path.join(dir, row.file);
    if (!fs.existsSync(abs)) {
      problems.push(`d: ${row.file} is in a manifest but not on disk`);
      continue;
    }
    const buf = fs.readFileSync(abs);
    row.sha256 = sha256(buf);
    if (row._manifestSha && row._manifestSha !== row.sha256) {
      problems.push(`integrity: ${row.file} changed after its manifest was written (sha256 differs)`);
    }
    const info = pngInfo(buf);
    if (!info) {
      problems.push(`integrity: ${row.file} is not a PNG`);
      continue;
    }
    row.pixels = `${info.w}x${info.h}`;
    if (row._manifestPixels && row._manifestPixels !== row.pixels) {
      problems.push(`integrity: ${row.file} is ${row.pixels}; its manifest says ${row._manifestPixels}`);
    }
    if (info.colourType === 3) {
      problems.push(`integrity: ${row.file} is a palette PNG (quantised); decision Q4 allows no lossy compression`);
    }
    const vp = VIEWPORTS[row.viewport];
    const fw = vp.w * vp.dpr;
    const fh = vp.h * vp.dpr;
    const band = BAND_LOGICAL_PX * vp.dpr;
    if (info.w !== fw) {
      problems.push(`integrity: ${row.file} is ${info.w} px wide; ${row.viewport} @${vp.dpr}x is ${fw}`);
    } else if (info.h < fh || (info.h - fh) % band !== 0) {
      problems.push(`integrity: ${row.file} is ${info.h} px high; expected ${fh} plus whole ${band} px band lines`);
    } else if (row.data === 'SAMPLE' && info.h === fh) {
      problems.push(`integrity: ${row.file} shows SAMPLE data without its SAMPLE band (plan 2.4)`);
    } else if (row._bandPx !== null && info.h - fh !== row._bandPx) {
      problems.push(`integrity: ${row.file}: band is ${info.h - fh} px; its manifest says ${row._bandPx}`);
    }
  }

  // identical_to across both routes (exposes states that flatten).
  const bySha = new Map();
  for (const r of rows) if (r.sha256) bySha.set(r.sha256, [...(bySha.get(r.sha256) ?? []), r.file]);
  for (const r of rows) r.identical_to = r.sha256 ? bySha.get(r.sha256).filter((f) => f !== r.file) : [];

  // (d) every PNG on disk is indexed. PNGs at the set's root are the legacy ones.
  const indexed = new Set(rows.map((r) => r.file));
  const legacy = [];
  for (const rel of walkPng(dir)) {
    if (!rel.includes('/')) {
      const buf = fs.readFileSync(path.join(dir, rel));
      const info = pngInfo(buf);
      legacy.push({
        file: rel, set: 'legacy', pixels: info ? `${info.w}x${info.h}` : null, sha256: sha256(buf),
        caution: legacyCaution(rel),
      });
    } else if (!indexed.has(rel)) {
      problems.push(`d: ${rel} is on disk but in no manifest`);
    }
  }

  // (b) nothing threw.
  for (const r of rows) if (r.threw) problems.push(`b: ${r.file} threw`);

  // (c) route C attempted no live host.
  const routeC = { run: mc ? 'yes' : 'not run' };
  if (mc) {
    const live = mc.verdict?.live_attempts;
    routeC.live_attempts = typeof live === 'number' ? live : null;
    routeC.missing_frames = Array.isArray(mc.missing) ? mc.missing.length : null;
    routeC.discarded = !!mc.discarded;
    if (mc.discarded) problems.push('c: the route C run was discarded by its guards');
    if (typeof live !== 'number') problems.push('c: manifest-route-c.json records no verdict.live_attempts');
    else if (live !== 0) problems.push(`c: route C attempted a live host ${live} time(s)`);
    for (const r of rows) {
      for (const h of r.blocked_hosts ?? []) {
        if (isLiveHost(String(h))) problems.push(`c: ${r.file}: live host ${h} was attempted`);
      }
    }
    // Summed over the rows, not read from the top-level verdict: a merged
    // manifest's verdict is only its latest run's.
    const probeRows = (mc.pictures || []).filter((r) => r.connectivity_probes > 0);
    routeC.connectivity_probes = probeRows.reduce((n, r) => n + r.connectivity_probes, 0);
    if (routeC.connectivity_probes) {
      notes.push(`route C: the Firestore SDK's connectivity test image (www.google.com/images/cleardot.gif) was attempted and aborted ${routeC.connectivity_probes} time(s), in ${probeRows.map((r) => r.file).join(', ')}; not a live-host attempt (guard.mjs isConnectivityProbe)`);
    }
    for (const e of mc.earlier_runs || []) {
      if (typeof e.live_attempts === 'number' && e.live_attempts !== 0) problems.push(`c: an earlier route C run (${e.route_c_run}) attempted a live host ${e.live_attempts} time(s)`);
    }
    if (routeC.missing_frames) notes.push(`route C left ${routeC.missing_frames} planned frame(s) uncaptured (see manifest-route-c.json missing)`);
  } else {
    problems.push(`c: no manifest-route-c.json: route C (the emulator run) has not run`);
  }

  // ── The 222 rule and the coverage report ──
  const ok = rows.filter((r) => r.sha256 && !r.threw);
  const has = (nn, viewport, theme, rm, state) =>
    ok.some((r) => r.section === nn && r.surface === null && r.viewport === viewport && r.theme === theme &&
      r.reducedMotion === rm && r.state === state);
  const missing = [];
  const missingDetail = [];
  const darkMissing = [];
  for (const s of SECTIONS) {
    let complete = true;
    let darkComplete = true;
    for (const vp of WIDTHS) {
      for (const st of countedStatesOf(s.nn)) {
        if (!has(s.nn, vp, 'light', false, st)) {
          complete = false;
          missingDetail.push({ section: s.id, viewport: vp, state: st });
        }
        if (!has(s.nn, vp, 'dark', false, st)) darkComplete = false;
      }
    }
    if (!complete) missing.push(s.id);
    if (!darkComplete) darkMissing.push(s.id);
  }
  if (missing.length) {
    problems.push(`a: ${missing.length} section(s) lack counted pictures: ${missing.join(', ')}`);
  }
  const rmSections = SECTIONS.filter((s) => ok.some((r) => r.section === s.nn && r.reducedMotion));
  const popBoth = SECTIONS.filter((s) => WIDTHS.every((vp) => has(s.nn, vp, 'light', false, 'populated')));
  const notPhotographed = mc
    ? []
    : ROUTE_C_SURFACES.map((id) => ({ id, reason: 'not photographed: needs the emulator' }));
  // Route A pictures the debug renderer cannot draw (sections.dart
  // OfflineGap; the camera writes no PNG and lists them here).
  for (const n of Array.isArray(ma.not_drawn_offline) ? ma.not_drawn_offline : []) {
    notPhotographed.push({ id: String(n.file ?? '?'), reason: `not drawable offline: ${n.reason ?? '?'}` });
  }

  const countBy = (list, key) => {
    const o = {};
    for (const r of list) o[key(r)] = (o[key(r)] ?? 0) + 1;
    return Object.fromEntries(Object.entries(o).sort(([x], [y]) => x.localeCompare(y)));
  };
  const overflows390 = {};
  for (const r of rows) {
    const n = r.overflows_total ?? r.overflows;
    if (r.viewport === '390x844' && n) overflows390[`${pad2(r.section)}-${r.slug}`] = (overflows390[`${pad2(r.section)}-${r.slug}`] ?? 0) + n;
  }
  const flattened = [];
  for (const r of rows) {
    if (r.state !== 'loading' && !r.state.startsWith('error')) continue;
    const twin = r.file.replace(`--${r.state}.png`, '--empty.png');
    if (r.identical_to.includes(twin)) flattened.push({ file: r.file, equals: twin });
  }

  // ── Comparison with another set (S11 verification) ──
  let compare = null;
  if (args.compare) {
    const otherDir = path.join(path.dirname(dir), args.compare);
    const otherIndex = path.join(otherDir, 'index.json');
    if (!fs.existsSync(otherIndex)) fail2(`no ${path.relative(REPO, otherIndex) || otherIndex}: build that set's index first`);
    const other = readJson(otherIndex);
    const twins = new Map((other.pictures ?? []).map((r) => [r.file, r]));
    const dayOf = (t) => (typeof t === 'string' ? t.slice(0, 10) : null);
    const sameDay = dayOf(ma.route_a_run) !== null && dayOf(ma.route_a_run) === dayOf(other.route_a_run);
    // Per picture when both rows say when they were taken: a later run that
    // only adds pictures (S5 populated) cannot move the counted rows' day.
    const pairSameDay = (r, t) => (dayOf(r.taken) && dayOf(t.taken) ? dayOf(r.taken) === dayOf(t.taken) : sameDay);
    // Pictures whose last screen shows the Dashboard and its hour greeting.
    const GREETING_SHELL = new Set(['drawer', 'rail-collapsed', 'notifications']);
    compare = { against: args.compare, same_day: sameDay, equal: 0, exceptions: [], differ: [], no_twin: [] };
    for (const r of rows) {
      if (!r.sha256) continue;
      const t = twins.get(r.file);
      if (!t) {
        compare.no_twin.push(r.file);
        problems.push(`compare: ${r.file} has no twin in ${args.compare}`);
      } else if (t.sha256 === r.sha256) {
        compare.equal += 1;
      } else if (r.section === 1) {
        compare.exceptions.push({ file: r.file, reason: '01-dashboard: the greeting changes with the hour' });
      } else if (r.section === 0 && GREETING_SHELL.has(r.surface)) {
        compare.exceptions.push({ file: r.file, reason: '00-shell shows the Dashboard greeting, which changes with the hour' });
      } else if (!pairSameDay(r, t) && args.allowDateChange) {
        compare.exceptions.push({ file: r.file, reason: `top-bar date: taken on ${dayOf(t.taken) ?? dayOf(other.route_a_run)} and ${dayOf(r.taken) ?? dayOf(ma.route_a_run)}` });
      } else {
        compare.differ.push(r.file);
        problems.push(`compare: ${r.file} differs from ${args.compare}${pairSameDay(r, t) ? '' : ' (taken on different days; re-run on the same day)'}`);
      }
    }
  }

  // ── Which checks gate ──
  const gate = args.compare ? ['b', 'd', 'integrity', 'compare'] : ['a', 'b', 'c', 'd', 'integrity'];
  const checkOk = (k) => !problems.some((p) => p.startsWith(`${k}:`));
  const checks = Object.fromEntries(['a', 'b', 'c', 'd', 'integrity', ...(args.compare ? ['compare'] : [])]
    .map((k) => [k, { ok: checkOk(k), gates: gate.includes(k) }]));
  const pass = gate.every(checkOk);

  // ── index.json ──
  const commitA = ma.commit ?? null;
  const commitC = mc?.commit ?? null;
  if (commitA && commitC && commitA !== commitC) {
    notes.push(`the routes were photographed on different commits: A ${commitA}, C ${commitC} (plan: both on commit 4)`);
  }
  const pictures = rows
    .map(({ _manifestSha, _manifestPixels, _bandPx, ...r }) => r)
    .sort((x, y) => x.file.localeCompare(y.file));
  const index = {
    set: args.set,
    commit: commitA ?? commitC,
    ...(commitA && commitC && commitA !== commitC ? { commit_route_c: commitC } : {}),
    flutter: ma.flutter ?? null,
    dart: ma.dart ?? null,
    route_a_run: ma.route_a_run ?? null,
    route_c_run: mc?.route_c_run ?? null,
    firebase_tools: mc?.firebase_tools ?? null,
    chromium: mc?.chromium ?? null,
    playwright: mc?.playwright ?? null,
    node: mc?.node ?? null,
    built_by: 'tool/shots/build_index.mjs',
    pictures,
    legacy,
    not_photographed: notPhotographed,
    totals: {
      pictures: pictures.length,
      legacy: legacy.length,
      by_route: countBy(pictures, (r) => r.route),
      by_state: countBy(pictures, (r) => r.state),
      by_folder: countBy(pictures, (r) => r.viewport + '-' + r.theme + (r.reducedMotion ? '-reduced-motion' : '')),
      by_data: countBy(pictures, (r) => r.data),
      captioned: pictures.filter((r) => r.caption).length,
      rule_222: {
        counted_states: COUNTED_STATES,
        counted_states_37_settings: COUNTED_STATES_BY_SECTION[37],
        viewports: WIDTHS,
        theme: 'light',
        counted_pictures: pictures.filter((r) => r.counts_for_222).length,
        sections_ok: SECTIONS.length - missing.length,
        missing,
        missing_detail: missingDetail,
      },
      coverage: {
        dark: { sections_complete: SECTIONS.length - darkMissing.length, missing: darkMissing,
          pictures: pictures.filter((r) => r.theme === 'dark').length },
        reduced_motion: { sections: rmSections.length, pictures: pictures.filter((r) => r.reducedMotion).length,
          missing: SECTIONS.filter((s) => !rmSections.includes(s)).map((s) => s.id) },
        populated: { sections_both_widths_light: popBoth.length,
          pictures: pictures.filter((r) => r.state === 'populated').length },
        error_no_access: { pictures: pictures.filter((r) => r.state === 'error-no-access').length },
      },
      overflows_390: overflows390,
      flattened,
      threw: pictures.filter((r) => r.threw).length,
      route_c: routeC,
    },
    checks,
    pass,
    problems,
    notes,
    ...(compare ? { compare } : {}),
  };

  // ── Report ──
  const t = index.totals;
  console.log(`set ${args.set} (${relDir}): ${t.pictures} pictures (${Object.entries(t.by_route).map(([k, v]) => `${k} ${v}`).join(', ') || 'none'}), ${t.legacy} legacy`);
  console.log(`  222 rule (light, both widths): ${t.rule_222.sections_ok}/37 sections, ${t.rule_222.counted_pictures} counted pictures; missing: ${JSON.stringify(missing)}`);
  console.log(`  dark: ${t.coverage.dark.sections_complete}/37 complete (${t.coverage.dark.pictures} pictures); reduced motion: ${t.coverage.reduced_motion.sections}/37 sections (${t.coverage.reduced_motion.pictures}); populated: ${t.coverage.populated.sections_both_widths_light}/37 at both widths in light (${t.coverage.populated.pictures} pictures)`);
  console.log(`  route C: ${routeC.run}${mc ? `, live attempts ${routeC.live_attempts}` : ''}; captioned: ${t.captioned}; threw: ${t.threw}; flattened: ${flattened.length}`);
  if (notPhotographed.length) console.log(`  not photographed (needs the emulator or not drawable offline): ${notPhotographed.map((n) => n.id).join(', ')}`);
  if (compare) {
    console.log(`  compare with ${compare.against}: ${compare.equal} equal, ${compare.exceptions.length} named exception(s), ${compare.differ.length} differ, ${compare.no_twin.length} without twin; same day: ${compare.same_day}`);
    for (const e of compare.exceptions) console.log(`    exception ${e.file}: ${e.reason}`);
  }
  for (const k of Object.keys(checks)) console.log(`  check ${k}: ${checks[k].ok ? 'ok' : 'FAIL'}${checks[k].gates ? '' : ' (reported, does not gate)'}`);
  for (const p of problems.slice(0, 40)) console.log(`  - ${p}`);
  if (problems.length > 40) console.log(`  - … ${problems.length - 40} more in index.json problems`);
  for (const n of notes) console.log(`  note: ${n}`);

  if (args.write) {
    fs.writeFileSync(path.join(dir, 'index.json'), `${JSON.stringify(index, null, 2)}\n`);
    fs.writeFileSync(path.join(dir, 'INDEX.md'), renderMarkdown(index));
    console.log(`wrote ${relDir}/index.json and ${relDir}/INDEX.md`);
  }
  console.log(pass ? 'index: PASS' : 'index: FAIL');
  process.exit(pass ? 0 : 1);
}

// ── INDEX.md ──────────────────────────────────────────────────────────

const COLUMNS = [
  ['1440 light', (r) => r.viewport === '1440x900' && r.theme === 'light' && !r.reducedMotion],
  ['1440 dark', (r) => r.viewport === '1440x900' && r.theme === 'dark' && !r.reducedMotion],
  ['390 light', (r) => r.viewport === '390x844' && r.theme === 'light' && !r.reducedMotion],
  ['390 dark', (r) => r.viewport === '390x844' && r.theme === 'dark' && !r.reducedMotion],
  ['RM', (r) => r.reducedMotion],
];

const mdEsc = (s) => String(s).replace(/\|/g, '\\|');

function renderMarkdown(ix) {
  const t = ix.totals;
  const out = [];
  out.push(`# Console screenshots: ${ix.set}`);
  out.push('');
  out.push(`Built by \`node tool/shots/build_index.mjs --set ${ix.set}\` from \`manifest-route-a.json\` and \`manifest-route-c.json\`. Generated; do not edit by hand.`);
  out.push('');
  out.push(`- Commit: ${ix.commit ?? 'n/a'}${ix.commit_route_c ? ` (route C: ${ix.commit_route_c})` : ''}. Flutter ${ix.flutter ?? 'n/a'}, Dart ${ix.dart ?? 'n/a'}; route A run ${ix.route_a_run ?? 'n/a'}; route C run ${ix.route_c_run ?? 'not run'}${ix.chromium ? `, Chromium ${ix.chromium}` : ''}${ix.firebase_tools ? `, firebase-tools ${ix.firebase_tools}` : ''}.`);
  out.push(`- Pictures: ${t.pictures} (${Object.entries(t.by_route).map(([k, v]) => `route ${k}: ${v}`).join(', ') || 'none'}); legacy: ${t.legacy}; SAMPLE data: ${t.by_data.SAMPLE ?? 0}; captioned: ${t.captioned}.`);
  out.push(`- **222 rule** (each section's 3 counted states at 1440 and 390, light): ${t.rule_222.sections_ok} of 37 sections, ${t.rule_222.counted_pictures} counted pictures. Missing: ${t.rule_222.missing.length ? t.rule_222.missing.join(', ') : 'none'}. Counted states: ${t.rule_222.counted_states.join(', ')}; for 37-settings: ${t.rule_222.counted_states_37_settings.join(', ')}.`);
  out.push(`- Dark: ${t.coverage.dark.sections_complete} of 37 complete. Reduced motion: ${t.coverage.reduced_motion.sections} of 37 sections. Populated (SAMPLE): ${t.coverage.populated.sections_both_widths_light} of 37 at both widths in light.`);
  out.push(`- Route C: ${t.route_c.run}${t.route_c.run === 'yes' ? `; live-host attempts: ${t.route_c.live_attempts}` : ''}. Threw: ${t.threw}.`);
  out.push(`- Checks: ${Object.entries(ix.checks).map(([k, v]) => `${k} ${v.ok ? 'ok' : 'FAIL'}${v.gates ? '' : ' (not gating)'}`).join(', ')}. **${ix.pass ? 'PASS' : 'FAIL'}**.`);
  if (ix.compare) {
    const c = ix.compare;
    out.push(`- Compared with ${c.against}: ${c.equal} equal, ${c.exceptions.length} named exceptions, ${c.differ.length} differ, ${c.no_twin.length} without twin (same day: ${c.same_day}).`);
  }
  out.push('');
  out.push('Cells: route (A, A-composed, C), "SAMPLE" for invented data, † for a captioned caveat. Overflow stripes are debug-only markers staff never see.');
  out.push('');
  if (ix.problems.length) {
    out.push('## Problems');
    out.push('');
    for (const p of ix.problems) out.push(`- ${mdEsc(p)}`);
    out.push('');
  }
  if (ix.not_photographed.length) {
    out.push('## Not photographed');
    out.push('');
    for (const n of ix.not_photographed) out.push(`- ${n.id}: ${n.reason}`);
    out.push('');
  }
  const ovf = Object.entries(t.overflows_390);
  out.push('## Overflows at 390 (today\'s state, not failures)');
  out.push('');
  out.push(ovf.length ? ovf.map(([k, v]) => `- ${k}: ${v}`).join('\n') : '- none recorded');
  out.push('');
  out.push('## Loading or error pictures identical to empty');
  out.push('');
  out.push(t.flattened.length ? t.flattened.map((f) => `- ${f.file}`).join('\n') : '- none');
  out.push('');

  const bySection = new Map();
  for (const r of ix.pictures) bySection.set(r.section, [...(bySection.get(r.section) ?? []), r]);
  for (const sec of [SHELL, ...SECTIONS]) {
    const list = bySection.get(sec.nn) ?? [];
    if (sec.nn === 0 && list.length === 0) continue;
    out.push(`## ${sec.id} · ${mdEsc(sec.label)}`);
    out.push('');
    const keys = [];
    const keyOf = (r) => `${r.surface ?? ''}--${r.state}`;
    if (sec.nn >= 1) for (const st of countedStatesOf(sec.nn)) keys.push(`--${st}`);
    for (const r of list) if (!keys.includes(keyOf(r))) keys.push(keyOf(r));
    const order = (k) => {
      const [surface, state] = k.split('--');
      return [surface ? SURFACES.indexOf(surface) + 1 : 0, STATES.indexOf(state)];
    };
    keys.sort((x, y) => {
      const [a1, a2] = order(x);
      const [b1, b2] = order(y);
      return a1 - b1 || a2 - b2;
    });
    out.push(`| Screen and state | ${COLUMNS.map(([h]) => h).join(' | ')} |`);
    out.push(`|---|${COLUMNS.map(() => '---').join('|')}|`);
    const captions = new Set();
    for (const k of keys) {
      const [surface, state] = k.split('--');
      const counted = sec.nn >= 1 && !surface && countedStatesOf(sec.nn).includes(state);
      const cells = COLUMNS.map(([h, pick], ci) => {
        const r = list.find((x) => keyOf(x) === k && pick(x));
        if (!r) return counted && ci !== 1 && ci !== 3 && ci !== 4 ? '**missing**' : '';
        if (r.caption) captions.add(r.caption);
        const tags = [r.route, r.data === 'SAMPLE' ? 'SAMPLE' : null, r.threw ? 'THREW' : null].filter(Boolean).join(' · ');
        return `[${tags}${r.caption ? ' †' : ''}](${r.file})`;
      });
      out.push(`| ${surface ? `${surface} · ` : ''}${state}${counted ? ' (222)' : ''} | ${cells.join(' | ')} |`);
    }
    out.push('');
    for (const c of captions) out.push(`† ${mdEsc(c)}`);
    if (captions.size) out.push('');
  }
  if (ix.legacy.length) {
    out.push('## Legacy pictures (not taken by the console camera)');
    out.push('');
    out.push('| File | Pixels | Caution |');
    out.push('|---|---|---|');
    for (const l of ix.legacy) out.push(`| [${l.file}](${l.file}) | ${l.pixels ?? '?'} | ${mdEsc(l.caution)} |`);
    out.push('');
  }
  return `${out.join('\n')}\n`;
}

main();
