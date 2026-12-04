/**
 * Browser camera (Route C) for the seven console surfaces the offline
 * camera cannot draw: Settings, booking detail, lead documents, campaign
 * routing panel, procurement sub-dialogs (diagnostics, send, approve,
 * vendor sheet), the access lockout and the sign-in form.
 *
 * It drives the real emulator-wired release build in Chromium against the
 * LOCAL Firestore and Auth emulators, with SAMPLE data only. Nothing here
 * can reach the live project: see browser/guard.mjs for the four guards
 * and the verdict. Plan: docs/admin-redesign/plan (batch 0.1, step S9);
 * study: browser-route.md.
 *
 * Build first (HEAVY, never into build/web):
 *
 *   flutter build web --release --no-pub --no-web-resources-cdn \
 *     --output "$PWD/build/web-shots" \
 *     --dart-define=FIRESTORE_EMULATOR=127.0.0.1:8080 \
 *     --dart-define=AUTH_EMULATOR=127.0.0.1:9099 \
 *     --dart-define=API_BASE=http://127.0.0.1:5055 \
 *     --dart-define=FORCE_SEMANTICS=true
 *
 * Run (HEAVY), with no credentials in the environment and no cached
 * sign-in reachable (fresh config folders; HOME is kept so ~/.cache still
 * holds the emulator jar). The driver refuses to start otherwise:
 *
 *   env -u GOOGLE_APPLICATION_CREDENTIALS -u FIREBASE_TOKEN -u CLOUDSDK_AUTH_ACCESS_TOKEN \
 *     XDG_CONFIG_HOME=$(mktemp -d) CLOUDSDK_CONFIG=$(mktemp -d) \
 *     firebase emulators:exec --only firestore,auth --project mavensfly \
 *     "node tool/shots/admin_console_browser.mjs --set before --commit $(git rev-parse --short HEAD)"
 *
 * Light, any time (no emulator, no browser, no network):
 *
 *   node tool/shots/admin_console_browser.mjs --list
 *
 * Options:
 *   --set <before|after-<batch>|scratch>   where pictures go (default scratch:
 *                                          build/shots/admin/, git-ignored)
 *   --commit <sha>                         recorded in the manifest
 *   --only <a,b>                           frames whose name contains any of these
 *   --passes <a,b>                         folders, e.g. 1440x900-light,390x844-dark
 *   --no-reduced-motion                    skip the 390 light reduced-motion pass
 *   --root <dir>                           the build (default build/web-shots)
 *   --settle-ms <n>                        wait before each picture (default 1500)
 *   --list                                 print the frame plan and self-checks, then exit
 *
 * Output: <set>/<W>x<H>-<theme>[-reduced-motion]/<nn>-<slug>[.<surface>]--<state>.png
 * and <set>/manifest-route-c.json. Pictures are written to a staging
 * folder under build/shots/ and moved into place only after the verdict.
 *
 * Exit codes:
 *   0  every planned frame captured, verdict clean
 *   An existing manifest-route-c.json is always merged, never replaced: rows
 *   whose PNG is still on disk are kept. A run that captured nothing leaves
 *   the set folder untouched and writes build/shots/route-c-failed-<run>.json.
 *   2  a guard failed (live host attempted, banner absent, wrong user
 *      agent, credentials in the environment, build not emulator-wired):
 *      the run's pictures are discarded
 *   3  verdict clean but some frames are missing, threw, or the real
 *      rules could not be proved restored in the emulator
 *   4  setup failed (Playwright, emulators, port 5055, seeding)
 */
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

import {
  ALLOWED_HOSTS, CHROMIUM_ARGS, GuardError, assertDesktopUA, assertEmulatorBanner,
  assertProcessEnv, assertTapAllowed, contextOptions, createNetLog, installContextGuards,
  installInitScripts, launchOptions, localFetch, verdict,
} from './browser/guard.mjs';
import {
  IDENTITIES, PROJECT, checkSampleConventions, clearAuth, clearFirestore, sampleDocs,
  seedIdentities, seedSample, setSeedLogger, signInForToken,
} from './browser/seed.mjs';
import { startStub } from './browser/stub.mjs';
import {
  buildVariant, putEmulatorRules, readRealRules, withRulesVariant,
} from './browser/rules-variant.mjs';

const REPO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const PLAYWRIGHT = '/opt/node22/lib/node_modules/playwright/index.mjs';
const BROWSERS = '/opt/pw-browsers';

// ── Arguments ──────────────────────────────────────────────────────────

function parseArgs(argv) {
  const a = {
    set: 'scratch', commit: null, only: null, passes: null, rm: true,
    root: 'build/web-shots', settleMs: 1500, list: false,
  };
  for (let i = 0; i < argv.length; i++) {
    const k = argv[i];
    const next = () => {
      const v = argv[++i];
      if (v === undefined) throw new Error(`${k} needs a value`);
      return v;
    };
    if (k === '--set') a.set = next();
    else if (k === '--commit') a.commit = next();
    else if (k === '--only') a.only = next().split(',').map((s) => s.trim()).filter(Boolean);
    else if (k === '--passes') a.passes = next().split(',').map((s) => s.trim()).filter(Boolean);
    else if (k === '--no-reduced-motion') a.rm = false;
    else if (k === '--root') a.root = next();
    else if (k === '--settle-ms') a.settleMs = Number(next());
    else if (k === '--list') a.list = true;
    else throw new Error(`unknown option ${k}`);
  }
  if (!/^(before|scratch|after-[A-Za-z0-9._-]+)$/.test(a.set)) {
    throw new Error(`--set must be before, scratch or after-<batch>; got ${a.set}`);
  }
  if (!Number.isFinite(a.settleMs) || a.settleMs < 0) throw new Error('--settle-ms must be a number');
  return a;
}

// ── The plan: passes and frames (PLAN section 6) ───────────────────────

const ALL_PASSES = [
  { w: 1440, h: 900, dpr: 1, theme: 'light', rm: false },
  { w: 1440, h: 900, dpr: 1, theme: 'dark', rm: false },
  { w: 390, h: 844, dpr: 2, theme: 'light', rm: false },
  { w: 390, h: 844, dpr: 2, theme: 'dark', rm: false },
  { w: 390, h: 844, dpr: 2, theme: 'light', rm: true },
];
const folderOf = (p) => `${p.w}x${p.h}-${p.theme}${p.rm ? '-reduced-motion' : ''}`;

const SECTIONS = {
  0: { slug: 'shell', label: 'Shell' },
  3: { slug: 'leads-and-crm', label: 'Leads & CRM' },
  5: { slug: 'booking-crm', label: 'Booking CRM' },
  6: { slug: 'marketing-pages', label: 'Marketing Pages' },
  13: { slug: 'procurement-desk', label: 'Procurement Desk' },
  37: { slug: 'settings', label: 'Settings' },
};

const CAPTION_RULES = 'Reachable only with a rules change: emulator-only rules variant (G01-S11)';
const CAPTION_RESIZE = 'Reached by resizing from 1440; a phone cannot reach it today (G05-P9)';
const CAPTION_RESIZE_LEADS = 'Opened at 1440 and resized: the camera could not scroll the 390 lead list to this row';
const CAPTION_STUB = 'Health answers come from a local SAMPLE stub, not the real API';

/**
 * Every frame, in the order the contexts take them. `phase`: E = empty
 * database (identities only), S = SAMPLE data, V = rules variant.
 */
const FRAMES = [
  // Phase E
  { id: 'signin', nn: 0, surface: 'sign-in', state: 'form', phase: 'E', ctx: 'form', who: null, data: 'none' },
  { id: 'settings-empty', nn: 37, surface: null, state: 'empty', phase: 'E', ctx: 'form', who: 'owner', data: 'none', counts: true },
  { id: 'settings-offline', nn: 37, surface: null, state: 'connection-lost', phase: 'E', ctx: 'offline', who: 'owner', data: 'none', counts: true },
  { id: 'lockout-checking', nn: 0, surface: 'lockout', state: 'checking', phase: 'E', ctx: 'lockout', who: 'newstaff', data: 'none' },
  { id: 'lockout-could-not-check', nn: 0, surface: 'lockout', state: 'could-not-check', phase: 'E', ctx: 'lockout', who: 'newstaff', data: 'none' },
  // Phase S
  { id: 'settings-populated', nn: 37, surface: null, state: 'populated', phase: 'S', ctx: 'owner', who: 'owner', data: 'SAMPLE', counts: true },
  { id: 'booking-a', nn: 5, surface: 'detail', state: 'populated', phase: 'S', ctx: 'owner', who: 'owner', data: 'SAMPLE' },
  { id: 'booking-b', nn: 5, surface: 'detail', state: 'empty', phase: 'S', ctx: 'owner', who: 'owner', data: 'SAMPLE' },
  { id: 'lead-a-detail', nn: 3, surface: 'detail', state: 'populated', phase: 'S', ctx: 'owner', who: 'owner', data: 'SAMPLE' },
  { id: 'lead-a-documents', nn: 3, surface: 'documents', state: 'populated', phase: 'S', ctx: 'owner', who: 'owner', data: 'SAMPLE' },
  { id: 'lead-b-documents', nn: 3, surface: 'documents', state: 'empty', phase: 'S', ctx: 'owner', who: 'owner', data: 'SAMPLE' },
  { id: 'routing-a', nn: 6, surface: 'routing', state: 'routed', phase: 'S', ctx: 'owner', who: 'owner', data: 'SAMPLE' },
  { id: 'routing-b', nn: 6, surface: 'routing', state: 'none', phase: 'S', ctx: 'owner', who: 'owner', data: 'SAMPLE' },
  { id: 'diag-ok', nn: 13, surface: 'diagnostics', state: 'stub-ok', phase: 'S', ctx: 'owner', who: 'owner', data: 'SAMPLE', caption: CAPTION_STUB, notes: ['stub-ok'] },
  { id: 'diag-down', nn: 13, surface: 'diagnostics', state: 'stub-down', phase: 'S', ctx: 'owner', who: 'owner', data: 'SAMPLE', caption: CAPTION_STUB, notes: ['stub-down'] },
  { id: 'send', nn: 13, surface: 'send', state: 'populated', phase: 'S', ctx: 'owner', who: 'owner', data: 'SAMPLE', desk: true },
  { id: 'approve', nn: 13, surface: 'approve', state: 'populated', phase: 'S', ctx: 'owner', who: 'owner', data: 'SAMPLE', desk: true },
  { id: 'vendor-sheet', nn: 13, surface: 'vendor-sheet', state: 'populated', phase: 'S', ctx: 'owner', who: 'owner', data: 'SAMPLE', desk: true },
  // Phase V
  { id: 'lockout-awaiting', nn: 0, surface: 'lockout', state: 'awaiting-access', phase: 'V', ctx: 'variant', who: 'noaccess', data: 'SAMPLE', caption: CAPTION_RULES, notes: ['rules-variant'] },
];

const frameName = (f) =>
  `${String(f.nn).padStart(2, '0')}-${SECTIONS[f.nn].slug}${f.surface ? `.${f.surface}` : ''}--${f.state}`;

function buildPlan(args) {
  let passes = ALL_PASSES.filter((p) => args.rm || !p.rm);
  if (args.passes) {
    const unknown = args.passes.filter((x) => !ALL_PASSES.some((p) => folderOf(p) === x));
    if (unknown.length) throw new Error(`unknown pass(es): ${unknown.join(', ')}`);
    passes = passes.filter((p) => args.passes.includes(folderOf(p)));
  }
  const frames = FRAMES.filter((f) => !args.only || args.only.some((o) => frameName(f).includes(o) || f.id === o));
  const planned = [];
  for (const p of passes) for (const f of frames) planned.push(`${folderOf(p)}/${frameName(f)}.png`);
  return { passes, frames, planned };
}

// ── Logging ────────────────────────────────────────────────────────────

const T0 = Date.now();
function log(m) {
  const s = Math.round((Date.now() - T0) / 1000);
  console.log(`[${String(Math.floor(s / 60)).padStart(2, '0')}:${String(s % 60).padStart(2, '0')}] ${m}`);
}

class SetupError extends Error {}

// ── Preflight (guard 1: the build) ─────────────────────────────────────

function preflightBuild(rootRel) {
  const root = path.resolve(REPO, rootRel);
  const checks = [];
  const fail = (m) => { throw new GuardError(`build: ${m}`); };
  if (path.resolve(root) === path.resolve(REPO, 'build/web')) fail('never photograph build/web; use build/web-shots');
  const main = path.join(root, 'main.dart.js');
  if (!fs.existsSync(main)) fail(`${main} is missing; build it first (see the header)`);
  const mainJs = fs.readFileSync(main, 'utf8');
  for (const s of ['127.0.0.1:8080', '127.0.0.1:9099']) {
    if (!mainJs.includes(s)) fail(`main.dart.js does not contain ${s}: not built with the emulator defines`);
    checks.push(`main.dart.js contains ${s}`);
  }
  const topJs = fs.readdirSync(root).filter((f) => f.endsWith('.js'));
  const withApi = topJs.filter((f) => fs.readFileSync(path.join(root, f), 'utf8').includes('127.0.0.1:5055'));
  if (!withApi.length) fail('no top-level .js contains 127.0.0.1:5055: API_BASE was not set');
  checks.push(`127.0.0.1:5055 in ${withApi.join(', ')}`);
  const live = topJs.filter((f) => fs.readFileSync(path.join(root, f), 'utf8').includes('api.mavensflytravel.com'));
  if (live.length) fail(`api.mavensflytravel.com still in ${live.join(', ')}`);
  checks.push(`api.mavensflytravel.com in none of ${topJs.length} .js files`);
  if (!fs.existsSync(path.join(root, 'vendor/firebase/firebase-app.js'))) fail('vendor/firebase/firebase-app.js is missing');
  checks.push('vendored Firebase SDK present');
  if (!fs.existsSync(path.join(root, 'canvaskit'))) fail('canvaskit/ is missing: built without --no-web-resources-cdn?');
  checks.push('canvaskit bundled');
  const deployable = path.resolve(REPO, 'build/web/main.dart.js');
  if (fs.existsSync(deployable) && fs.readFileSync(deployable, 'utf8').includes('127.0.0.1:8080')) {
    fail('build/web/main.dart.js is emulator-wired; the deployable folder must stay clean');
  }
  checks.push('build/web is not emulator-wired');
  return { root, checks };
}

function preflightTools() {
  if (!fs.existsSync(PLAYWRIGHT)) throw new SetupError(`Playwright not found at ${PLAYWRIGHT}`);
  process.env.PLAYWRIGHT_BROWSERS_PATH ||= BROWSERS;
  if (process.env.PLAYWRIGHT_BROWSERS_PATH !== BROWSERS) {
    log(`note: PLAYWRIGHT_BROWSERS_PATH is ${process.env.PLAYWRIGHT_BROWSERS_PATH}, plan says ${BROWSERS}`);
  }
  if (!fs.existsSync(process.env.PLAYWRIGHT_BROWSERS_PATH)) {
    throw new SetupError(`no browsers at ${process.env.PLAYWRIGHT_BROWSERS_PATH}`);
  }
  let version = null;
  try {
    version = JSON.parse(fs.readFileSync(path.join(path.dirname(PLAYWRIGHT), 'package.json'), 'utf8')).version;
  } catch {}
  return { playwright: version };
}

async function pingEmulators() {
  const out = {};
  const bodies = {};
  for (const [name, url] of [['firestore', 'http://127.0.0.1:8080/'], ['auth', 'http://127.0.0.1:9099/']]) {
    try {
      const r = await localFetch(url);
      const raw = await r.text();
      bodies[name] = { status: r.status, raw };
      const t = raw.replace(/\s+/g, ' ').slice(0, 120);
      out[name] = `${r.status} ${t}`;
      log(`  ${name} emulator: ${out[name]}`);
    } catch (e) {
      throw new SetupError(`${name} emulator not reachable at ${url}: ${e.message}`);
    }
  }
  // Prove these ARE the emulators before any bulk DELETE or 'Bearer owner'
  // write goes to the ports: the Firestore emulator answers "Ok" at its
  // root; the Auth emulator answers JSON at its root (authEmulator) or at
  // its project config endpoint.
  if (bodies.firestore.status !== 200 || bodies.firestore.raw.trim() !== 'Ok') {
    throw new SetupError('127.0.0.1:8080 does not answer like the Firestore emulator (expected 200 "Ok")');
  }
  let authOk = false;
  try { authOk = bodies.auth.status === 200 && 'authEmulator' in JSON.parse(bodies.auth.raw); } catch { authOk = false; }
  if (!authOk) {
    try {
      const r = await localFetch('http://127.0.0.1:9099/emulator/v1/projects/mavensfly/config');
      const j = await r.json();
      authOk = r.ok && j !== null && typeof j === 'object';
      out.auth_config = `${r.status}`;
    } catch { authOk = false; }
  }
  if (!authOk) throw new SetupError('127.0.0.1:9099 does not answer like the Auth emulator');
  return out;
}

// ── Page primitives (browser-route.md 3.0) ─────────────────────────────

/** Everything Flutter told the a11y layer: aria-labels, input values and leaf text. */
function pageText(page) {
  return page.evaluate(() => {
    const bits = [];
    const walk = (root) => {
      root.querySelectorAll('*').forEach((e) => {
        const l = e.getAttribute && e.getAttribute('aria-label');
        if (l) bits.push(l);
        if (e.value && typeof e.value === 'string' && e.type !== 'password') bits.push(e.value);
        if (e.childElementCount === 0 && e.textContent && e.textContent.trim()) bits.push(e.textContent.trim());
        if (e.shadowRoot) walk(e.shadowRoot);
      });
    };
    walk(document);
    return bits.join('\n');
  });
}

async function waitForAny(page, texts, timeout = 60000, { all = false } = {}) {
  const deadline = Date.now() + timeout;
  let last = '';
  while (Date.now() < deadline) {
    last = await pageText(page);
    const hits = texts.filter((t) => last.includes(t));
    if (all ? hits.length === texts.length : hits.length) return hits[0];
    await page.waitForTimeout(500);
  }
  const err = new Error(`timed out after ${timeout} ms waiting for ${all ? 'all of' : 'any of'} ${JSON.stringify(texts)}`);
  err.pageText = last;
  throw err;
}

async function waitGone(page, text, timeout = 15000) {
  const deadline = Date.now() + timeout;
  while (Date.now() < deadline) {
    if (!(await pageText(page)).includes(text)) return true;
    await page.waitForTimeout(400);
  }
  return false;
}

async function hasLabel(page, label) {
  return page.evaluate((label) => {
    const walk = (root) => {
      for (const e of root.querySelectorAll('*')) {
        if (e.getAttribute('aria-label') === label) {
          const r = e.getBoundingClientRect();
          if (r.width > 0 && r.height > 0) return true;
        }
        if (e.shadowRoot && walk(e.shadowRoot)) return true;
      }
      return false;
    };
    return walk(document);
  }, label);
}

/**
 * Taps the semantics node labelled [label]: finds matching nodes (exact
 * aria-label line or exact leaf text), keeps the visible ones inside
 * [region], picks the first, the last, or the one nearest [near], walks
 * up to the nearest flt-tappable ancestor (Flutter's SemanticsAction.tap
 * path) and clicks it. Falls back to a mouse click at the node's centre.
 * Refuses forbidden controls (guard.mjs).
 */
async function tap(page, label, { exact = true, region = null, near = null, pick = 'first', optional = false, dry = false } = {}) {
  assertTapAllowed(label, await pageText(page));
  const res = await page.evaluate(({ label, exact, region, near, pick }) => {
    const norm = (s) => (s || '').replace(/\s+/g, ' ').trim();
    const hit = (s, want, ex) => {
      if (!s) return false;
      if (!ex) return norm(s).includes(want);
      return norm(s) === want || String(s).split('\n').some((l) => norm(l) === want);
    };
    const all = [];
    const walk = (root) => {
      for (const e of root.querySelectorAll('*')) {
        all.push(e);
        if (e.shadowRoot) walk(e.shadowRoot);
      }
    };
    walk(document);
    const vis = (r) => r.width > 0 && r.height > 0 && r.bottom > 0 && r.right > 0 &&
      r.top < innerHeight && r.left < innerWidth;
    const inRegion = (r) => {
      if (!region) return true;
      const cx = r.left + r.width / 2;
      const cy = r.top + r.height / 2;
      return (region.xMin ?? -1e9) <= cx && cx <= (region.xMax ?? 1e9) &&
        (region.yMin ?? -1e9) <= cy && cy <= (region.yMax ?? 1e9);
    };
    const find = (want, ex) => all
      .filter((e) => hit(e.getAttribute('aria-label'), want, ex) ||
        (e.childElementCount === 0 && hit(e.textContent, want, ex)))
      .map((e) => ({ e, r: e.getBoundingClientRect() }))
      .filter((c) => vis(c.r) && inRegion(c.r));
    let cands = find(label, exact);
    if (!cands.length) return { ok: false, reason: 'not found' };
    if (near) {
      const anchors = find(near, false);
      if (!anchors.length) return { ok: false, reason: `anchor "${near}" not found` };
      const a = anchors[0].r;
      const ax = a.left + a.width / 2;
      const ay = a.top + a.height / 2;
      const d = (c) => Math.hypot(c.r.left + c.r.width / 2 - ax, (c.r.top + c.r.height / 2 - ay) * 2);
      cands.sort((x, y) => d(x) - d(y));
    } else if (pick === 'last') {
      cands = cands.reverse();
    }
    const c = cands[0];
    let t = c.e;
    while (t && !(t.hasAttribute && t.hasAttribute('flt-tappable'))) {
      t = t.parentElement || (t.getRootNode && t.getRootNode() !== document ? t.getRootNode().host : null);
    }
    const box = { x: Math.round(c.r.left + c.r.width / 2), y: Math.round(c.r.top + c.r.height / 2) };
    if (t) {
      const targetLabel = t.getAttribute('aria-label') || (t.childElementCount === 0 ? t.textContent : '') || '';
      return { ok: true, method: 'flt-tappable', targetLabel, box, candidates: cands.length, mark: (t.dataset.shotsTap = String(Math.random()).slice(2)) };
    }
    return { ok: true, method: 'mouse', targetLabel: '', box, candidates: cands.length };
  }, { label, exact, region, near, pick });
  if (!res.ok) {
    if (optional) return res;
    throw new Error(`tap "${label}": ${res.reason}`);
  }
  // Second guard: the node that will actually receive the tap.
  for (const line of String(res.targetLabel).split('\n')) {
    if (line.trim()) assertTapAllowed(line.trim(), '');
  }
  if (dry) return res; // located only; the caller clicks
  if (res.method === 'flt-tappable') {
    await page.evaluate((mark) => {
      const walk = (root) => {
        for (const e of root.querySelectorAll('[flt-tappable]')) {
          if (e.dataset.shotsTap === mark) { delete e.dataset.shotsTap; e.click(); return true; }
        }
        for (const e of root.querySelectorAll('*')) if (e.shadowRoot && walk(e.shadowRoot)) return true;
        return false;
      };
      walk(document);
    }, res.mark);
  } else {
    await page.mouse.click(res.box.x, res.box.y);
  }
  return res;
}

/**
 * Types into the [i]-th text field on screen, top to bottom. The first
 * `input` in the DOM is not a field: Flutter's autofill form adds a hidden
 * `<input type="submit" class="submitBtn">` (first trial run), and its
 * autofill inputs may sit off screen. So only text-entry inputs with a
 * real box inside the viewport count; inputs stacked at the same spot
 * (the semantics input and the editing element) count once. The field is
 * focused with a real click at its centre, as a person would.
 */
async function typeNth(page, i, value) {
  const fields = await page.evaluate(() => {
    const out = [];
    const skip = new Set(['submit', 'hidden', 'range', 'checkbox', 'radio', 'button', 'image', 'reset', 'file']);
    const walk = (root) => {
      for (const e of root.querySelectorAll('input, textarea')) {
        if (skip.has((e.getAttribute('type') || 'text').toLowerCase())) continue;
        const r = e.getBoundingClientRect();
        if (r.width < 4 || r.height < 4) continue;
        if (r.bottom <= 0 || r.right <= 0 || r.top >= innerHeight || r.left >= innerWidth) continue;
        const cs = getComputedStyle(e);
        if (cs.visibility === 'hidden' || cs.display === 'none') continue;
        out.push({ x: Math.round(r.left + r.width / 2), y: Math.round(r.top + r.height / 2) });
      }
      for (const e of root.querySelectorAll('*')) if (e.shadowRoot) walk(e.shadowRoot);
    };
    walk(document);
    out.sort((a, b) => a.y - b.y || a.x - b.x);
    return out.filter((f, k) => k === 0 || Math.abs(f.y - out[k - 1].y) > 8 || Math.abs(f.x - out[k - 1].x) > 8);
  });
  if (fields.length <= i) {
    throw new Error(`typeNth: wanted text field ${i + 1}, found ${fields.length} on screen`);
  }
  await page.mouse.click(fields[i].x, fields[i].y);
  await page.waitForTimeout(350);
  await page.keyboard.type(value, { delay: 25 });
}

async function escapeAll(page, n = 3) {
  for (let i = 0; i < n; i++) {
    await page.keyboard.press('Escape').catch(() => {});
    await page.waitForTimeout(400);
  }
}

/** Taps the first of [labels] that exists (last match: the top-most dialog), else Escape. */
async function closeWith(page, labels) {
  for (const l of labels) {
    const r = await tap(page, l, { pick: 'last', optional: true });
    if (r.ok) { await page.waitForTimeout(900); return l; }
  }
  await escapeAll(page, 1);
  return 'Escape';
}

// The phone layout has a menu button labelled "Open navigation". Its label
// can reach the page as leaf text rather than as an exact aria-label, so
// either counts (390 trials, 4 Dec: hasLabel alone said "not a phone", and
// the driver wheeled the Dashboard instead of the drawer).
const isPhone = async (page) => (await hasLabel(page, 'Open navigation')) ||
  (await pageText(page)).split('\n').some((l) => l.trim() === 'Open navigation');

async function mainRegion(page) {
  return (await isPhone(page)) ? null : { xMin: 260 };
}

/**
 * Opens a console section through the rail (wide) or the drawer (phone).
 * The rail is a lazy ListView, so it wheels until the label is built.
 */
async function railGo(page, label) {
  const vp = page.viewportSize();
  const phone = await isPhone(page);
  if (phone) {
    // A real click on the menu button. A semantics click opened the drawer
    // and it closed again about a second later (390 trials, 4 Dec), so the
    // drawer must still be open half a second after it first shows.
    const drawerOpen = async () => (await pageText(page)).split('\n').some((l) => l.trim() === 'OPERATIONS');
    const r = await tap(page, 'Open navigation', { dry: true });
    let open = false;
    for (let k = 0; k < 2 && !open; k++) {
      await page.mouse.click(r.box.x, r.box.y);
      await page.waitForTimeout(1200);
      open = (await drawerOpen()) && (await page.waitForTimeout(600), await drawerOpen());
      if (!open) log(`  drawer: not open (or closed again) after click ${k + 1} on "Open navigation"`);
    }
    if (!open) throw new Error('drawer: "Open navigation" did not open the navigation drawer and keep it open');
  }
  const region = { xMax: phone ? 280 : 260 };
  const dbg = process.env.SHOTS_DEBUG_RAIL ? async (step) => {
    const t = (await pageText(page)).split('\n').map((l) => l.trim());
    log(`  [rail-debug] ${step}: OPERATIONS=${t.includes('OPERATIONS')} Dashboard=${t.includes('Dashboard')} ${label}=${t.includes(label)}`);
    await page.screenshot({ path: path.join(process.env.SHOTS_DEBUG_RAIL, `rail-${label.replace(/\W+/g, '_')}-${step}.png`) }).catch(() => {});
  } : async () => {};
  await dbg('opened');
  await page.mouse.move(110, Math.round(vp.height / 2));
  await page.mouse.wheel(0, -5000);
  await page.waitForTimeout(500);
  await dbg('wheel-up');
  for (let i = 0; i < 18; i++) {
    const r = await tap(page, label, { region, optional: true });
    if (i < 2) await dbg(`iter${i}-${r.ok ? 'found' : r.reason.replace(/\W+/g, '_')}`);
    if (r.ok) { await page.waitForTimeout(1500); return r; }
    await page.mouse.move(110, Math.round(vp.height / 2));
    await page.mouse.wheel(0, 320);
    await page.waitForTimeout(450);
  }
  throw new Error(`rail: "${label}" not found after scrolling`);
}

/**
 * Wheels the main area down until one of [texts] is on the page. Lists
 * are built lazily: at 390 the rows sit below the figure cards and do not
 * exist in the page until they are scrolled near (390 trials, 4 Dec).
 */
async function scrollUntil(page, texts, { steps = 14, dy = 450 } = {}) {
  const vp = page.viewportSize();
  for (let i = 0; i <= steps; i++) {
    const t = await pageText(page);
    const hit = texts.find((x) => t.includes(x));
    if (hit) return hit;
    await page.mouse.move(Math.round(vp.width * 0.3), Math.round(vp.height * 0.6));
    await page.mouse.wheel(0, dy);
    await page.waitForTimeout(600);
  }
  throw new Error(`scrolled ${steps} times and found none of ${JSON.stringify(texts)}`);
}

/** Wheels the page until the node labelled [label] is well inside the viewport. */
async function bringIntoView(page, label) {
  const vp = page.viewportSize();
  for (let i = 0; i < 16; i++) {
    const r = await page.evaluate((label) => {
      const walk = (root) => {
        for (const e of root.querySelectorAll('*')) {
          const l = e.getAttribute('aria-label');
          const t = e.childElementCount === 0 ? e.textContent : null;
          if ((l && l.includes(label)) || (t && t.trim() === label)) {
            const b = e.getBoundingClientRect();
            if (b.width > 0 && b.height > 0) return { top: b.top, bottom: b.bottom };
          }
          if (e.shadowRoot) { const x = walk(e.shadowRoot); if (x) return x; }
        }
        return null;
      };
      return walk(document);
    }, label);
    if (!r) return false;
    if (r.top >= 60 && r.bottom <= vp.height - 80) return true;
    const delta = Math.max(-600, Math.min(600, r.top - vp.height / 3));
    await page.mouse.move(Math.round(vp.width / 2), Math.round(vp.height / 2));
    await page.mouse.wheel(0, delta);
    await page.waitForTimeout(500);
  }
  return false;
}

// ── Pictures ───────────────────────────────────────────────────────────

const sha256 = (b) => crypto.createHash('sha256').update(b).digest('hex');
const pngSize = (b) => ({ w: b.readUInt32BE(16), h: b.readUInt32BE(20) });

/** A blank, network-less page whose canvas adds the SAMPLE band below a picture. */
async function openCompositor(browser) {
  const ctx = await browser.newContext({ viewport: { width: 200, height: 200 }, serviceWorkers: 'block' });
  await ctx.route('**/*', (r) => r.abort('blockedbyclient'));
  const page = await ctx.newPage();
  await page.setContent('<!doctype html><meta charset="utf-8"><title>band</title><body></body>');
  return { ctx, page };
}

/**
 * The band's look, the same as Route A's (tool/shots/admin/camera.dart
 * _withSampleBand): #7A1F1F, white Nunito Bold 13 px, letter spacing 0.6 px
 * (all times the pixel ratio). The face is the repository's own TTF, handed
 * to the compositor page as bytes (that page makes no request).
 */
const BAND_FONT_FILE = path.join(REPO, 'assets/google_fonts/Nunito-Bold.ttf');
let bandFontB64 = null;
function bandFont() {
  if (bandFontB64 === null) {
    bandFontB64 = fs.existsSync(BAND_FONT_FILE) ? fs.readFileSync(BAND_FONT_FILE).toString('base64') : '';
  }
  return bandFontB64;
}

/**
 * Draws [raw] unchanged and a band of 28 logical px per line below it
 * (PLAN 2.4: "SAMPLE DATA · test harness"; caveat captions add a line,
 * and a line too long for the width wraps onto another).
 * Lossless PNG out.
 */
async function composeBand(comp, raw, dpr, lines) {
  const dataUrl = await comp.page.evaluate(async ({ b64, dpr, lines, fontB64 }) => {
    let family = 'sans-serif';
    if (fontB64) {
      try {
        if (!document.fonts.check('700 12px BandNunito')) {
          const fontBytes = Uint8Array.from(atob(fontB64), (c) => c.charCodeAt(0));
          const face = new FontFace('BandNunito', fontBytes.buffer, { weight: '700' });
          document.fonts.add(await face.load());
        }
        family = 'BandNunito, sans-serif';
      } catch { /* the generic face; the picture above the band is unaffected */ }
    }
    const bytes = Uint8Array.from(atob(b64), (c) => c.charCodeAt(0));
    const bmp = await createImageBitmap(new Blob([bytes], { type: 'image/png' }),
      { colorSpaceConversion: 'none', premultiplyAlpha: 'none' });
    const lineH = 28 * dpr;
    const pad = 12 * dpr;
    const font = `700 ${13 * dpr}px ${family}`;
    // Wrap each line to the picture's width (a caption was cut off with
    // an ellipsis at 390 px, 4 Dec): one band row per wrapped line.
    const m = document.createElement('canvas').getContext('2d');
    m.font = font;
    if ('letterSpacing' in m) m.letterSpacing = `${0.6 * dpr}px`;
    const rows = [];
    for (const text of lines) {
      let cur = '';
      for (const w of String(text).split(' ')) {
        const next = cur ? `${cur} ${w}` : w;
        if (cur && m.measureText(next).width > bmp.width - 2 * pad) { rows.push(cur); cur = w; } else cur = next;
      }
      rows.push(cur);
    }
    const c = document.createElement('canvas');
    c.width = bmp.width;
    c.height = bmp.height + lineH * rows.length;
    const g = c.getContext('2d', { colorSpace: 'srgb' });
    g.drawImage(bmp, 0, 0);
    g.fillStyle = '#7A1F1F';
    g.fillRect(0, bmp.height, c.width, lineH * rows.length);
    g.fillStyle = '#ffffff';
    g.textBaseline = 'middle';
    g.font = font;
    if ('letterSpacing' in g) g.letterSpacing = `${0.6 * dpr}px`;
    rows.forEach((t, i) => g.fillText(t, pad, bmp.height + lineH * i + lineH / 2));
    const blob = await new Promise((r) => c.toBlob(r, 'image/png'));
    const url = await new Promise((r) => { const fr = new FileReader(); fr.onload = () => r(fr.result); fr.readAsDataURL(blob); });
    return { url, rows: rows.length };
  }, { b64: raw.toString('base64'), dpr, lines, fontB64: bandFont() });
  const png = Buffer.from(dataUrl.url.slice(dataUrl.url.indexOf(',') + 1), 'base64');
  const size = pngSize(png);
  const rawSize = pngSize(raw);
  const bandPx = 28 * dpr * dataUrl.rows;
  if (size.w !== rawSize.w || size.h !== rawSize.h + bandPx || dataUrl.rows < lines.length) {
    throw new Error(`band: composed ${size.w}x${size.h} from ${rawSize.w}x${rawSize.h}`);
  }
  return { png, bandPx };
}

// ── The run ────────────────────────────────────────────────────────────

async function main() {
  const args = parseArgs(process.argv.slice(2));
  process.chdir(REPO);
  const plan = buildPlan(args);

  if (args.list) return listPlan(args, plan);

  const runId = new Date().toISOString().replace(/[:.]/g, '-');
  const outDir = args.set === 'scratch'
    ? path.join(REPO, 'build/shots/admin')
    : path.join(REPO, 'docs/admin-redesign/screenshots', args.set);
  const staging = path.join(REPO, 'build/shots/route-c-staging', runId);
  const debugDir = path.join(REPO, 'build/shots/route-c-debug', runId);
  const commit = args.commit ?? (() => {
    try { return execFileSync('git', ['rev-parse', '--short', 'HEAD'], { cwd: REPO }).toString().trim(); } catch { return null; }
  })();

  const netlog = createNetLog();
  const run = {
    set: args.set, route: 'C', commit, route_c_run: new Date().toISOString(), finished: null,
    node: process.version, playwright: null, chromium: null,
    firebase_tools: process.env.SHOTS_FIREBASE_TOOLS || null,
    project: PROJECT, allowed_hosts: ALLOWED_HOSTS, chromium_args: CHROMIUM_ARGS,
    build: null, emulators: null, identities: {}, rules: { initial: null, variant: null },
    stub_calls: [], contexts: [], pictures: [], failures: [], missing: [], verdict: null,
    planned: plan.planned.length,
    caveats: [
      { note: 'rules-variant', caption: CAPTION_RULES },
      { note: 'resize-fallback', caption: CAPTION_RESIZE },
      { note: 'resize-fallback (leads)', caption: CAPTION_RESIZE_LEADS },
      { note: 'stub-ok / stub-down', caption: CAPTION_STUB },
    ],
  };
  const written = []; // staging paths
  let creds = null; // per-run passwords; never logged or written
  let realRules = null;
  let browser = null;
  let stub = null;
  let comp = null;

  const assertNoLive = () => {
    const v = verdict(netlog);
    if (!v.ok) throw new GuardError(`live host attempted: ${v.live.map((b) => b.url).slice(0, 3).join(' | ')}`);
  };

  // One context per (identity, width, theme[, motion]).
  const runContext = async (pass, name, fn) => {
    const ctxName = `${folderOf(pass)}/${name}`;
    netlog.current = `${ctxName}/boot`;
    const context = await browser.newContext(contextOptions(pass));
    await installInitScripts(context, { dark: pass.theme === 'dark' });
    await installContextGuards(context, netlog, ctxName);
    const page = await context.newPage();
    const rec = {
      name: ctxName, pass: folderOf(pass), started: new Date().toISOString(), ua: null,
      gotos: 0, signedIn: false, banner: null, authEmulatorInfo: false,
      consoleErrors: [], pageErrors: [], frames: [],
    };
    page.on('console', (m) => {
      const t = m.text();
      if (/You are using the Auth Emulator/.test(t)) rec.authEmulatorInfo = true;
      if (m.type() === 'error') rec.consoleErrors.push({ during: netlog.current, text: t.slice(0, 300) });
    });
    page.on('pageerror', (e) => rec.pageErrors.push({ during: netlog.current, text: String(e).slice(0, 300) }));
    page.on('dialog', (d) => d.dismiss().catch(() => {}));
    const ctl = {
      page, context, rec, pass,
      // Only before sign-in: a reload of a signed-in page sends a token
      // lookup to live identitytoolkit (browser-route.md 1.2 i).
      goto: async () => {
        if (rec.signedIn || rec.gotos > 0) throw new GuardError(`${ctxName}: a second goto or a goto after sign-in`);
        rec.gotos++;
        await page.goto(`${stub.base}/admin`, { waitUntil: 'domcontentloaded', timeout: 60000 });
      },
    };
    log(`context ${ctxName}`);
    try {
      rec.ua = await assertDesktopUA(page);
      await fn(ctl);
    } catch (e) {
      if (e instanceof GuardError) throw e;
      // A context that cannot sign in loses its frames, not the run.
      log(`  context ${ctxName} FAILED: ${e.message}`);
      run.failures.push({ frame: ctxName, error: e.message });
      try {
        fs.mkdirSync(debugDir, { recursive: true });
        const base = path.join(debugDir, `${ctxName.replace(/\//g, '__')}__context`);
        fs.writeFileSync(`${base}.txt`, `${e.stack}\n\n--- page text ---\n${e.pageText ?? await pageText(page)}`);
        await page.screenshot({ path: `${base}.png` });
      } catch {}
    } finally {
      netlog.current = `${ctxName}/close`;
      await context.close().catch(() => {});
      rec.finished = new Date().toISOString();
      run.contexts.push(rec);
    }
    assertNoLive();
  };

  /** Signs in; returns once the post-sign-in marker shows. Asserts the banner. */
  const signIn = async (ctl, who, creds, { until, banner = true }) => {
    const { page, rec } = ctl;
    if (rec.gotos === 0) await ctl.goto();
    await waitForAny(page, ['Forgot password?'], 120000);
    await page.waitForTimeout(800);
    const before = netlog.authEmulatorRequests;
    rec.authBefore = before;
    await typeNth(page, 0, creds[who].email);
    await typeNth(page, 1, creds[who].password);
    rec.signedIn = true;
    rec.identity = creds[who].email;
    await page.keyboard.press('Enter');
    const hit = await waitForAny(page, until, 120000);
    if (banner) rec.banner = await assertEmulatorBanner(page, netlog, before);
    log(`  signed in as ${creds[who].email}: "${hit}"${rec.banner ? `, banner ok, ${rec.banner.authEmulatorRequests} auth-emulator requests` : ', banner checked later'}`);
    return hit;
  };

  const signedInMarkers = ['Open navigation', 'Dashboard'];
  const waitConsole = async (page) => {
    await waitForAny(page, signedInMarkers, 120000);
    if (!(await waitGone(page, 'Forgot password?', 20000))) throw new Error('still on the sign-in form');
    await page.waitForTimeout(2500);
  };

  /** Runs one frame: open -> capture -> close; a failure is recorded and the context carries on. */
  const shoot = async (ctl, id, { open, close, settleMs }) => {
    const f = plan.frames.find((x) => x.id === id);
    if (!f) return null;
    const { page, pass, rec } = ctl;
    const name = frameName(f);
    const key = `${folderOf(pass)}/${name}`;
    netlog.current = key;
    const errsBefore = rec.consoleErrors.length;
    let extra = {};
    let failed = false;
    try {
      extra = (await open()) || {};
      await page.mouse.move(0, 0);
      await page.waitForTimeout(settleMs ?? args.settleMs);
      const text = await pageText(page);
      const threw = text.includes('The console failed to render');
      const raw = await page.screenshot({ animations: 'disabled', caret: 'hide', scale: 'device' });
      const notes = [...(f.notes || []), ...(extra.notes || [])];
      const captions = [f.caption, extra.caption].filter(Boolean);
      let png = raw;
      let bandPx = 0;
      if (f.data === 'SAMPLE') {
        ({ png, bandPx } = await composeBand(comp, raw, pass.dpr, ['SAMPLE DATA · test harness', ...captions]));
      }
      const rel = `${folderOf(pass)}/${name}.png`;
      const file = path.join(staging, rel);
      fs.mkdirSync(path.dirname(file), { recursive: true });
      fs.writeFileSync(file, png);
      written.push(file);
      const size = pngSize(png);
      const sec = SECTIONS[f.nn];
      const row = {
        file: rel, route: 'C', section: f.nn, label: sec.label, slug: sec.slug, surface: f.surface,
        width: pass.w, viewport: `${pass.w}x${pass.h}`, pixels: `${size.w}x${size.h}`, dpr: pass.dpr,
        theme: pass.theme, reducedMotion: pass.rm, state: f.state,
        counts_for_222: !!f.counts && pass.theme === 'light' && !pass.rm,
        data: f.data,
        overrides: [
          `identity=${f.who ? IDENTITIES[f.who].email : 'none (signed out)'}`,
          `rules=${f.phase === 'V' ? 'variant' : 'real'}`,
          `api=${f.id === 'diag-down' ? 'stub-down' : 'stub-ok'}`,
          `database=${f.phase === 'E' ? 'identities only' : 'SAMPLE'}`,
          ...(f.id === 'settings-offline' ? ['browser=offline'] : []),
        ],
        identical_to: [], overflows: null, threw, notes, caption: captions.join(' · ') || null,
        blocked_hosts: [...new Set(netlog.blocked.filter((b) => b.during === key && b.kind !== 'probe').map((b) => b.host))],
        // The Firestore SDK's network test image (guard.mjs isConnectivityProbe), aborted.
        connectivity_probes: netlog.blocked.filter((b) => b.during === key && b.kind === 'probe').length,
        sha256: sha256(png), raw_sha256: sha256(raw), band_px: bandPx,
        reached: extra.reached || 'normal', marker: extra.marker || null,
        console_errors: rec.consoleErrors.length - errsBefore,
        context: rec.name, captured_at: new Date().toISOString(),
      };
      if (threw) run.failures.push({ frame: key, error: 'The console failed to render' });
      run.pictures.push(row);
      rec.frames.push(rel);
      log(`  shot ${rel} ${row.pixels}${bandPx ? ` (+${bandPx}px band)` : ''}${threw ? ' THREW' : ''}${row.reached !== 'normal' ? ` [${row.reached}]` : ''}`);
    } catch (e) {
      if (e instanceof GuardError) throw e;
      failed = true;
      log(`  FAILED ${key}: ${e.message}`);
      run.failures.push({ frame: key, error: e.message });
      try {
        fs.mkdirSync(debugDir, { recursive: true });
        const base = path.join(debugDir, key.replace(/\//g, '__'));
        fs.writeFileSync(`${base}.txt`, `${e.stack}\n\n--- page text ---\n${e.pageText ?? await pageText(page)}`);
        await page.screenshot({ path: `${base}.png` });
      } catch {}
    } finally {
      if (close) {
        try { await close(); } catch (e) {
          if (e instanceof GuardError) throw e;
          log(`  close after ${key}: ${e.message}; pressing Escape`);
          await escapeAll(page);
        }
      } else if (failed) {
        await escapeAll(page);
      }
    }
    assertNoLive();
    return null;
  };

  const want = (ctxKind) => plan.frames.some((f) => f.ctx === ctxKind);

  try {
    // ── Guards before anything starts ──
    const envProblems = assertProcessEnv();
    if (envProblems.length) throw new GuardError(`environment: ${envProblems.join('; ')}`);
    run.build = preflightBuild(args.root);
    for (const c of run.build.checks) log(`  build ok: ${c}`);
    Object.assign(run, preflightTools());
    run.emulators = await pingEmulators();

    // ── Emulator state ──
    setSeedLogger(log);
    try {
      await clearFirestore();
      await clearAuth();
    } catch (e) { throw new SetupError(e.message); }
    realRules = readRealRules(REPO);
    run.rules.initial = await putEmulatorRules(realRules, { log });
    try { creds = await seedIdentities(); } catch (e) { throw new SetupError(e.message); }
    for (const [k, v] of Object.entries(creds)) run.identities[k] = { email: v.email, via: v.via };

    // ── Local origin and browser ──
    try {
      stub = await startStub({ root: run.build.root, log });
    } catch (e) { throw new SetupError(e.message); }
    run.stub_calls = stub.calls;
    const { chromium } = await import(PLAYWRIGHT);
    browser = await chromium.launch(launchOptions());
    run.chromium = browser.version();
    log(`Chromium ${run.chromium}, Playwright ${run.playwright}, Node ${process.version}`);
    comp = await openCompositor(browser);

    // ── Phase E: identities only ──
    for (const pass of plan.passes) {
      if (want('form')) {
        await runContext(pass, 'form', async (ctl) => {
          const { page } = ctl;
          await shoot(ctl, 'signin', {
            open: async () => {
              await ctl.goto();
              await waitForAny(page, ['Forgot password?'], 120000);
              await page.waitForTimeout(1500);
              return {
                marker: 'Forgot password?',
                notes: pass.theme === 'dark' ? ['sign-in page does not follow the console theme (admin_screen.dart:335)'] : [],
              };
            },
          });
          if (!plan.frames.some((f) => f.id === 'settings-empty')) return;
          await signIn(ctl, 'owner', creds, { until: signedInMarkers });
          await waitConsole(page);
          await shoot(ctl, 'settings-empty', {
            open: async () => {
              await railGo(page, 'Settings');
              await waitForAny(page, ['Brand Logo'], 60000);
              return { marker: 'Brand Logo' };
            },
          });
        });
      }
      if (want('offline')) {
        await runContext(pass, 'offline', async (ctl) => {
          const { page, context } = ctl;
          await signIn(ctl, 'owner', creds, { until: signedInMarkers });
          await waitConsole(page);
          await shoot(ctl, 'settings-offline', {
            open: async () => {
              // Offline before Settings is first opened in this context.
              await context.setOffline(true);
              await railGo(page, 'Settings');
              await page.waitForTimeout(10000);
              const t = await pageText(page);
              return { marker: `fixed 10 s after opening Settings offline (Brand Logo ${t.includes('Brand Logo') ? 'shown' : 'not shown'})` };
            },
          });
        });
      }
      if (want('lockout')) {
        await runContext(pass, 'lockout', async (ctl) => {
          const { page } = ctl;
          let early = null;
          await shoot(ctl, 'lockout-checking', {
            settleMs: 400,
            open: async () => {
              // The banner is asserted after this picture: "Checking your
              // access…" lasts only about six seconds.
              early = await signIn(ctl, 'newstaff', creds, {
                until: ['Checking your access…', 'Could not check your access'], banner: false,
              });
              if (early !== 'Checking your access…') throw new Error(`"Checking your access…" was not seen (got "${early}")`);
              return { marker: 'Checking your access…' };
            },
          });
          if (!ctl.rec.signedIn) await signIn(ctl, 'newstaff', creds, { until: ['Could not check your access'] });
          if (ctl.rec.signedIn && !ctl.rec.banner) {
            ctl.rec.banner = await assertEmulatorBanner(page, netlog, ctl.rec.authBefore);
          }
          await shoot(ctl, 'lockout-could-not-check', {
            open: async () => {
              // No custom retry in the app: Riverpod 3.3.2's default (10
              // retries, 0.2 s doubling to 6.4 s) around the stream's own
              // five attempts (about 6 s) is roughly 100 s before this
              // screen shows (first Route C trial: still "Checking" at 90 s).
              const t0 = Date.now();
              await waitForAny(page, ['Could not check your access'], 240000);
              return { marker: `Could not check your access (after ${Math.round((Date.now() - t0) / 1000)} s more)` };
            },
          });
        });
      }
    }

    // ── Phase S: SAMPLE data ──
    if (want('owner')) {
      try { await seedSample(new Date()); } catch (e) { throw new SetupError(e.message); }
      for (const pass of plan.passes) {
        await runContext(pass, 'owner', async (ctl) => {
          await ownerSurfaces(ctl);
        });
      }
    }

    // ── Phase V: the emulator-only rules variant ──
    if (want('variant')) {
      try {
        // The probe identity's token, used only for the node-side rules probes.
        const idToken = await signInForToken(creds.noaccess.email, creds.noaccess.password);
        const { record } = await withRulesVariant(
          { realRules, noaccessEmail: creds.noaccess.email, idToken, log },
          async () => {
            for (const pass of plan.passes) {
              await runContext(pass, 'variant', async (ctl) => {
                await shoot(ctl, 'lockout-awaiting', {
                  open: async () => {
                    await signIn(ctl, 'noaccess', creds, { until: ['Awaiting access', 'Could not check your access'] });
                    await waitForAny(ctl.page, ['Awaiting access'], 60000);
                    return { marker: 'Awaiting access' };
                  },
                });
              });
            }
          });
        run.rules.variant = record;
      } catch (e) {
        if (e instanceof GuardError) throw e;
        run.rules.variant = e.rulesRecord ?? { error: e.message };
        run.failures.push({ frame: 'rules-variant', error: e.message });
        log(`  rules variant: ${e.message}`);
      }
      if (run.rules.variant && run.rules.variant.restored === false) {
        run.failures.push({ frame: 'rules-variant', error: 'real rules not proved restored in the emulator' });
      }
    }

    // ── Verdict and output ──
    run.verdict = verdict(netlog);
    if (!run.verdict.ok) throw new GuardError('live host attempted (see verdict)');
    return finish({ ok: true });
  } catch (e) {
    const guard = e instanceof GuardError;
    log(`${guard ? 'GUARD FAILURE' : e instanceof SetupError ? 'SETUP FAILURE' : 'ERROR'}: ${e.message}`);
    run.verdict = verdict(netlog);
    run.failures.push({ frame: 'run', error: e.message, guard });
    return finish({ ok: false, guard, setup: e instanceof SetupError || !guard });
  } finally {
    await comp?.ctx.close().catch(() => {});
    await browser?.close().catch(() => {});
    await stub?.close().catch(() => {});
  }

  // ── The owner's SAMPLE surfaces, one context per pass ──
  async function ownerSurfaces(ctl) {
    const { page, pass } = ctl;
    await signIn(ctl, 'owner', creds, { until: signedInMarkers });
    await waitConsole(page);
    const restoreViewport = async () => {
      const vp = page.viewportSize();
      if (vp.width !== pass.w || vp.height !== pass.h) {
        await page.setViewportSize({ width: pass.w, height: pass.h });
        await page.waitForTimeout(2000);
      }
    };

    // Settings, populated.
    await shoot(ctl, 'settings-populated', {
      open: async () => {
        await railGo(page, 'Settings');
        await waitForAny(page, ['Brand Logo'], 60000);
        return { marker: 'Brand Logo' };
      },
    });

    // Booking detail: A (three services) and B (none).
    // Booking CRM opens on "View: Needs attention", which leaves out a
    // booking with nothing to do (SAMPLE Customer B). Switch the view to
    // "All bookings" when the customer is not listed (first Route C trial).
    const openBooking = async (customer, verify) => {
      await railGo(page, 'Booking CRM');
      await waitForAny(page, ['View: Needs attention', 'View: All bookings'], 60000);
      let lens = null;
      if (!(await waitForAny(page, [customer], 15000).catch(() => null))) {
        await tap(page, 'View: Needs attention', { region: await mainRegion(page) });
        await page.waitForTimeout(900);
        await tap(page, 'View: All bookings', { pick: 'last' });
        await page.waitForTimeout(1200);
        await waitForAny(page, [customer], 30000);
        lens = 'view switched to "All bookings" (the default "Needs attention" leaves this booking out)';
      }
      await tap(page, customer, { region: await mainRegion(page) });
      await page.waitForTimeout(1500);
      if (!(await pageText(page)).includes('HISTORY')) {
        await tap(page, 'Open', { near: customer });
      }
      await waitForAny(page, ['DOCUMENTS', 'HISTORY'], 45000, { all: true });
      await waitForAny(page, [verify], 20000);
      return lens;
    };
    const closeBooking = async () => {
      await closeWith(page, ['Close']);
      await waitGone(page, 'HISTORY', 10000);
      await escapeAll(page, 1); // the side peek or bottom sheet
    };
    await shoot(ctl, 'booking-a', {
      open: async () => {
        const lens = await openBooking('SAMPLE Customer A', 'SAMPLE task: collect passport copies');
        return { marker: 'DOCUMENTS + HISTORY + SAMPLE task', notes: lens ? [lens] : [] };
      },
      close: closeBooking,
    });
    await shoot(ctl, 'booking-b', {
      open: async () => {
        const lens = await openBooking('SAMPLE Customer B', 'Add a service and the paperwork it needs appears here.');
        return { marker: 'DOCUMENTS + "Add a service…"', notes: lens ? [lens] : [] };
      },
      close: closeBooking,
    });

    // Lead detail and documents: lead A (two documents) and lead B (none).
    // At 390 the lead rows sit under six stacked figure cards and the list
    // did not move under the mouse wheel (390 trials, 4 Dec), so, as for the
    // desk, the dialog is opened at 1440 and the page resized back to 390.
    // Whether a finger can scroll there was not tested.
    let leadMode = 'normal';
    const leadExtra = () => (leadMode === 'resize-fallback'
      ? { reached: 'resize-fallback', notes: ['resize-fallback'], caption: CAPTION_RESIZE_LEADS }
      : { reached: 'normal' });
    const openLeadDialog = async (customer) => {
      leadMode = 'normal';
      await railGo(page, 'Leads & CRM');
      if (!(await waitForAny(page, [customer], 15000).catch(() => null))) {
        try {
          await scrollUntil(page, [customer], { steps: 6 });
        } catch (e) {
          if (pass.w >= 1000) throw e;
          log(`  leads at ${pass.w}: ${e.message}; resize fallback`);
          await page.setViewportSize({ width: 1440, height: 900 });
          await page.waitForTimeout(2500);
          await waitForAny(page, [customer], 30000);
          leadMode = 'resize-fallback';
        }
      }
      await bringIntoView(page, customer);
      await tap(page, customer, { region: await mainRegion(page) });
      await page.waitForTimeout(1500);
      const t = await pageText(page);
      if (!t.split('\n').some((l) => l.trim() === 'Documents')) {
        await tap(page, 'Open', { near: customer });
      }
      await waitForAny(page, ['Documents'], 45000);
      if (leadMode === 'resize-fallback') {
        await page.setViewportSize({ width: pass.w, height: pass.h });
        await page.waitForTimeout(2500);
      }
    };
    let leadDialogOpen = false;
    const closeLeadDialog = async () => {
      await closeWith(page, ['Close']);
      await escapeAll(page, 1);
      leadDialogOpen = false;
      await restoreViewport();
    };
    await shoot(ctl, 'lead-a-detail', {
      open: async () => {
        await openLeadDialog('SAMPLE Customer D');
        leadDialogOpen = true;
        return { marker: 'Documents', ...leadExtra() };
      },
      // Left open for the documents frame that follows, unless it is not planned.
      close: plan.frames.some((f) => f.id === 'lead-a-documents') ? undefined : closeLeadDialog,
    });
    await shoot(ctl, 'lead-a-documents', {
      open: async () => {
        if (!leadDialogOpen) { await openLeadDialog('SAMPLE Customer D'); leadDialogOpen = true; }
        await tap(page, 'Documents', { pick: 'last' });
        await waitForAny(page, ['Customer documents'], 30000);
        await waitForAny(page, ['SAMPLE passport scan'], 30000);
        return { marker: 'Customer documents + SAMPLE passport scan', ...leadExtra() };
      },
      close: async () => {
        await closeWith(page, ['Close', 'Done', 'OK']);
        await waitGone(page, 'Customer documents', 8000);
        await closeWith(page, ['Close']);
        await escapeAll(page, 1);
        leadDialogOpen = false;
        await restoreViewport();
      },
    });
    await shoot(ctl, 'lead-b-documents', {
      open: async () => {
        await openLeadDialog('SAMPLE Customer E');
        await tap(page, 'Documents', { pick: 'last' });
        await waitForAny(page, ['No documents were uploaded with this booking.'], 30000);
        return { marker: 'No documents were uploaded with this booking.', ...leadExtra() };
      },
      close: async () => {
        await closeWith(page, ['Close', 'Done', 'OK']);
        await waitGone(page, 'Customer documents', 8000);
        await closeWith(page, ['Close']);
        await escapeAll(page, 1);
        await restoreViewport();
      },
    });

    // Campaign routing panel: A (routed to a supplier) and B (no routing).
    const openRouting = async (campaign) => {
      await railGo(page, 'Marketing Pages');
      await waitForAny(page, [campaign], 60000);
      await tap(page, 'Edit content & settings', { near: campaign });
      let found = await waitForAny(page, ['Campaign routing'], 20000).catch(() => null);
      if (!found) {
        // If the panel sits behind a tab in the editor, try the likely tab once.
        await tap(page, 'Routing', { optional: true });
        await waitForAny(page, ['Campaign routing'], 20000);
      }
      await bringIntoView(page, 'Campaign routing');
    };
    const closeRouting = async () => {
      await closeWith(page, ['Cancel']); // never "Save draft"
      await waitGone(page, 'Campaign routing', 10000);
    };
    await shoot(ctl, 'routing-a', {
      open: async () => { await openRouting('SAMPLE campaign A (routed)'); return { marker: 'Campaign routing' }; },
      close: closeRouting,
    });
    await shoot(ctl, 'routing-b', {
      open: async () => { await openRouting('SAMPLE campaign B (no routing)'); return { marker: 'Campaign routing' }; },
      close: closeRouting,
    });

    // Procurement Desk: Diagnostics against the stub, ok then down.
    const openDesk = async () => {
      await railGo(page, 'Procurement Desk');
      // "Diagnostics" sits at the top; at 390 the REQUESTS tabs are below
      // the fold and the desk does not scroll there (G05-P9).
      await waitForAny(page, ['REQUESTS', 'Diagnostics'], 60000);
    };
    const openDiagnostics = async (mode) => {
      stub.setMode(mode);
      await openDesk();
      await tap(page, 'Diagnostics', { region: await mainRegion(page) });
      await waitForAny(page, ['API server'], 30000);
      if (!(await waitGone(page, 'checking…', 30000))) throw new Error('Diagnostics rows still "checking…" after 30 s');
    };
    const closeDiagnostics = async () => {
      stub.setMode('ok');
      await closeWith(page, ['Close']);
      await waitGone(page, 'Copy report', 8000);
    };
    await shoot(ctl, 'diag-ok', {
      open: async () => { await openDiagnostics('ok'); return { marker: 'API server, no row checking…' }; },
      close: closeDiagnostics,
    });
    await shoot(ctl, 'diag-down', {
      open: async () => { await openDiagnostics('down'); return { marker: 'API server, no row checking…' }; },
      close: closeDiagnostics,
    });

    // Procurement Desk: the request dialog's send and approve dialogs,
    // and the vendor dialog's sheet panel. At 390 the desk may not
    // scroll (G05-P9): fall back to opening at 1440 and resizing.
    const desk = { mode: 'normal', requestOpen: false };
    const at1440 = async () => {
      await page.setViewportSize({ width: 1440, height: 900 });
      await page.waitForTimeout(2500);
    };
    const backTo390IfFallback = async () => {
      if (desk.mode === 'resize-fallback') {
        await page.setViewportSize({ width: pass.w, height: pass.h });
        await page.waitForTimeout(2500);
      }
    };
    const openRequestDialog = async () => {
      await openDesk();
      await tap(page, 'REQUESTS');
      // The list opens on the "Open" filter; the SAMPLE request has quotes
      // in (QUOTATIONS_RECEIVED), so choose "All" (first Route C trial).
      await page.waitForTimeout(800);
      await tap(page, 'All', { region: await mainRegion(page) });
      await page.waitForTimeout(1200);
      await waitForAny(page, ['SAMPLE Customer C'], 30000);
      const row = await tap(page, 'SAMPLE Customer C', { region: await mainRegion(page) });
      await page.waitForTimeout(1500);
      if (!(await pageText(page)).split('\n').some((l) => l.trim() === 'Send to vendors')) {
        // A row tap opens the quick view. The nearest "Open" to the row is
        // the "Open" FILTER chip just above it, which empties the list
        // (fourth trial), so use the row's own Open button (same height,
        // to the right) or else the last "Open" below the row (the peek
        // panel's button, or the phone's bottom sheet).
        const y = row.box.y;
        let o = await tap(page, 'Open', { region: { yMin: y - 22, yMax: y + 22, xMin: row.box.x }, optional: true });
        if (!o.ok) o = await tap(page, 'Open', { region: { yMin: y + 22 }, pick: 'last' });
      }
      await waitForAny(page, ['Send to vendors'], 30000);
      desk.requestOpen = true;
    };
    const reachRequestDialog = async () => {
      if (desk.requestOpen) {
        if (desk.mode === 'resize-fallback') await at1440();
        return;
      }
      try {
        await openRequestDialog();
        desk.mode = 'normal';
      } catch (e) {
        if (pass.w >= 1000) throw e;
        log(`  desk at ${pass.w}: ${e.message}; resize fallback`);
        await escapeAll(page);
        await at1440();
        await openRequestDialog();
        desk.mode = 'resize-fallback';
      }
    };
    const fallbackExtra = () => (desk.mode === 'resize-fallback'
      ? { reached: 'resize-fallback', notes: ['resize-fallback'], caption: CAPTION_RESIZE }
      : { reached: 'normal' });
    const sendTitles = ['Send MF-REQ-20991231-0001 to vendors', 'Re-send MF-REQ-20991231-0001 to vendors?'];

    await shoot(ctl, 'send', {
      open: async () => {
        await reachRequestDialog();
        await tap(page, 'Send to vendors', { pick: 'last' });
        const title = await waitForAny(page, sendTitles, 30000);
        await backTo390IfFallback();
        return { marker: title, ...fallbackExtra() };
      },
      close: async () => {
        if (desk.mode === 'resize-fallback') await at1440();
        const t = await pageText(page);
        if (sendTitles.some((s) => t.includes(s))) {
          await closeWith(page, ['Cancel', 'Close']); // never "Send to vendors now"
          for (const s of sendTitles) await waitGone(page, s, 8000);
        }
      },
    });
    await shoot(ctl, 'approve', {
      open: async () => {
        await reachRequestDialog();
        await tap(page, 'Approve', { near: 'SAMPLE Supplier 1' });
        await waitForAny(page, ['Approve this quotation?'], 30000);
        await backTo390IfFallback();
        return { marker: 'Approve this quotation?', ...fallbackExtra() };
      },
      close: async () => {
        if (desk.mode === 'resize-fallback') await at1440();
        if ((await pageText(page)).includes('Approve this quotation?')) {
          await tap(page, 'Cancel', { pick: 'last' }); // never the confirm
          await waitGone(page, 'Approve this quotation?', 8000);
        }
        if (desk.requestOpen) { await closeWith(page, ['Close']); desk.requestOpen = false; }
        await escapeAll(page, 1);
        await restoreViewport();
      },
    });
    let vendorMode = 'normal';
    const openVendorSheet = async () => {
      await openDesk();
      // The tab, not the "2 VENDORS" figure card above it (first Route C trial).
      await tap(page, 'VENDORS', { near: 'DELIVERY' });
      await waitForAny(page, ['SAMPLE Supplier 1'], 30000);
      await tap(page, 'Edit', { near: 'SAMPLE Supplier 1' });
      const hit = await waitForAny(page, ['Create sheet', 'Re-share'], 30000);
      await bringIntoView(page, hit);
      return hit;
    };
    await shoot(ctl, 'vendor-sheet', {
      open: async () => {
        let hit;
        try {
          hit = await openVendorSheet();
          vendorMode = 'normal';
        } catch (e) {
          if (pass.w >= 1000) throw e;
          log(`  vendor dialog at ${pass.w}: ${e.message}; resize fallback`);
          await escapeAll(page);
          await at1440();
          hit = await openVendorSheet();
          vendorMode = 'resize-fallback';
          await page.setViewportSize({ width: pass.w, height: pass.h });
          await page.waitForTimeout(2500);
          // After the resize the dialog is back at its top. In 390 dark the
          // taller text pushed the sheet panel below the fold and the
          // "Re-share" button was not built yet (first before set, 4 Dec),
          // so scroll the dialog to the panel's own field label.
          await scrollUntil(page, ['Vendor Sheet ID'], { steps: 8, dy: 300 }).catch(() => null);
          const seen = (await bringIntoView(page, 'Vendor Sheet ID')) || (await bringIntoView(page, hit));
          if (!seen) throw new Error('vendor dialog at 390: the Sheet Gateway panel could not be brought into view');
        }
        return vendorMode === 'resize-fallback'
          ? { marker: hit, reached: 'resize-fallback', notes: ['resize-fallback'], caption: CAPTION_RESIZE }
          : { marker: hit, reached: 'normal' };
      },
      close: async () => {
        await closeWith(page, ['Cancel', 'Close']); // never Save
        await escapeAll(page, 1);
        await restoreViewport();
      },
    });
  }

  function finish({ ok, guard = false, setup = false }) {
    run.finished = new Date().toISOString();
    run.stub_calls = stub ? stub.calls : run.stub_calls;
    // identical_to: other files with the same sha256 (exposes states that flatten).
    const bySha = {};
    for (const r of run.pictures) (bySha[r.sha256] ||= []).push(r.file);
    for (const r of run.pictures) r.identical_to = bySha[r.sha256].filter((f) => f !== r.file);
    const captured = new Set(run.pictures.map((r) => r.file));
    run.missing = plan.planned.filter((f) => !captured.has(f));
    run.totals = {
      planned: plan.planned.length, captured: run.pictures.length, missing: run.missing.length,
      threw: run.pictures.filter((r) => r.threw).length,
      by_state: countBy(run.pictures, (r) => r.state),
      by_folder: countBy(run.pictures, (r) => r.file.split('/')[0]),
      by_reached: countBy(run.pictures, (r) => r.reached),
      settings_for_222: run.pictures.filter((r) => r.counts_for_222).map((r) => r.file),
    };

    if (guard || !run.verdict || !run.verdict.ok) {
      // Discard: nothing from a run that failed a guard is kept.
      fs.rmSync(staging, { recursive: true, force: true });
      fs.rmSync(debugDir, { recursive: true, force: true });
      run.discarded = true;
      const failed = path.join(REPO, 'build/shots', `route-c-failed-${runId}.json`);
      fs.mkdirSync(path.dirname(failed), { recursive: true });
      fs.writeFileSync(failed, `${JSON.stringify(run, null, 2)}\n`);
      log(`run DISCARDED; ${written.length} picture(s) deleted; record: ${path.relative(REPO, failed)}`);
      return 2;
    }

    if (run.pictures.length === 0) {
      // Nothing was captured (for example the emulators were not reachable or
      // seeding failed): keep the set folder and its manifest exactly as they
      // are, and write this run's record next to the other failure records.
      fs.rmSync(staging, { recursive: true, force: true });
      const failed = path.join(REPO, 'build/shots', `route-c-failed-${runId}.json`);
      fs.mkdirSync(path.dirname(failed), { recursive: true });
      fs.writeFileSync(failed, `${JSON.stringify(run, null, 2)}\n`);
      log(`no picture captured; ${path.relative(REPO, outDir)} left untouched; record: ${path.relative(REPO, failed)}`);
      return setup ? 4 : 3;
    }

    // Move the pictures into place, then write or merge the manifest.
    fs.mkdirSync(outDir, { recursive: true });
    for (const r of run.pictures) {
      const dst = path.join(outDir, r.file);
      fs.mkdirSync(path.dirname(dst), { recursive: true });
      fs.copyFileSync(path.join(staging, r.file), dst);
    }
    fs.rmSync(staging, { recursive: true, force: true });
    const manifestPath = path.join(outDir, 'manifest-route-c.json');
    let manifest = run;
    if (fs.existsSync(manifestPath)) {
      // Always merge: this run replaces only the rows it captured again. An
      // earlier row is kept while its PNG is still on disk (so the index never
      // finds an unlisted file) and is marked with the run that took it; a
      // frame this run attempted and failed is flagged on the kept row.
      const old = JSON.parse(fs.readFileSync(manifestPath, 'utf8'));
      const failedNow = new Set(run.missing);
      const kept = (old.pictures || [])
        .filter((r) => !captured.has(r.file) && fs.existsSync(path.join(outDir, r.file)))
        .map((r) => ({
          ...r,
          from_run: r.from_run || old.route_c_run || null,
          ...(failedNow.has(r.file) ? { last_attempt_failed: run.route_c_run || runId } : {}),
        }));
      manifest = { ...run, pictures: [...kept, ...run.pictures].sort((a, b) => a.file.localeCompare(b.file)),
        earlier_runs: [...(old.earlier_runs || []), { route_c_run: old.route_c_run, commit: old.commit, captured: (old.pictures || []).length, live_attempts: old.verdict?.live_attempts ?? null, connectivity_probes: old.verdict?.connectivity_probes ?? null }] };
      // Frames this run missed but an earlier run still covers are not missing from the set.
      const keptFiles = new Set(kept.map((r) => r.file));
      manifest.missing = run.missing.filter((f) => !keptFiles.has(f));
      manifest.missing_this_run = run.missing;
      if (kept.length) log(`kept ${kept.length} row(s) from earlier run(s) whose PNG is still on disk`);
    } else {
      manifest.pictures.sort((a, b) => a.file.localeCompare(b.file));
    }
    fs.writeFileSync(manifestPath, `${JSON.stringify(manifest, null, 2)}\n`);
    log(`wrote ${run.pictures.length} picture(s) and ${path.relative(REPO, manifestPath)}`);
    log(`verdict: live attempts ${run.verdict.live_attempts}, expected aborts ${run.verdict.expected_count}, other aborts ${run.verdict.other_count}, Firestore connectivity probes aborted ${run.verdict.connectivity_probes}`);
    if (run.missing.length) log(`missing ${run.missing.length}: ${run.missing.slice(0, 8).join(', ')}${run.missing.length > 8 ? ' …' : ''}`);
    if (setup) return 4;
    const incomplete = !ok || run.missing.length > 0 || run.totals.threw > 0 ||
      run.failures.length > 0;
    return incomplete ? 3 : 0;
  }
}

function countBy(rows, key) {
  const out = {};
  for (const r of rows) out[key(r)] = (out[key(r)] || 0) + 1;
  return out;
}

// ── --list: the plan and the light self-checks ─────────────────────────

function listPlan(args, plan) {
  console.log(`Route C plan (set ${args.set}): ${plan.passes.length} pass(es) x ${plan.frames.length} frame(s) = ${plan.planned.length} pictures`);
  for (const p of plan.passes) {
    console.log(`\n${folderOf(p)}  (viewport ${p.w}x${p.h}, dpr ${p.dpr}, ${p.w * p.dpr}x${p.h * p.dpr} px)`);
    for (const f of plan.frames) {
      const tags = [f.phase, f.who ? IDENTITIES[f.who].email : 'signed out', f.data,
        f.counts && p.theme === 'light' && !p.rm ? 'counts for 222' : null, ...(f.notes || [])].filter(Boolean);
      console.log(`  ${frameName(f)}.png  [${tags.join(', ')}]`);
    }
  }
  const problems = checkSampleConventions();
  console.log(`\nSAMPLE data: ${Object.keys(sampleDocs()).length} documents; convention problems: ${problems.length}`);
  for (const p of problems) console.log(`  ${p}`);
  let rulesOk = false;
  try {
    const real = readRealRules(REPO);
    const v = buildVariant(real);
    rulesOk = v.length > real.length && v.includes('allow get: if request.auth != null && request.auth.token.email == email;');
    console.log(`rules variant: builds from firestore.rules (+${v.length - real.length} chars), written only to the emulator`);
  } catch (e) {
    console.log(`rules variant: ${e.message}`);
  }
  console.log(`allowed hosts: ${ALLOWED_HOSTS.join(', ')}`);
  console.log(`playwright: ${fs.existsSync(PLAYWRIGHT) ? PLAYWRIGHT : 'MISSING'}; browsers: ${fs.existsSync(BROWSERS) ? BROWSERS : 'MISSING'}`);
  return problems.length || !rulesOk ? 1 : 0;
}

// ── Entry ──────────────────────────────────────────────────────────────

main().then((code) => { process.exitCode = code ?? 0; }, (e) => {
  console.error(e?.stack || e);
  process.exitCode = e instanceof GuardError ? 2 : 4;
});
