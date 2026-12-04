/**
 * The network guards of the browser camera (Route C).
 *
 * The emulator-wired build still carries the live Firebase config
 * (lib/data/firebase/firebase_bootstrap.dart:22-33), so "it only talks to
 * the emulators" is not something the build alone can promise. Four
 * independent layers make it true, and a fifth step proves it after the
 * fact (browser-route.md section 1.4):
 *
 *   1. Build      the four --dart-defines and build/web-shots (checked by
 *                 the driver's preflight, not here).
 *   2. Chromium   --no-proxy-server and a host-resolver rule that maps
 *                 every name except 127.0.0.1 to NOTFOUND. This is the
 *                 layer that also stops index.html's preconnect and
 *                 dns-prefetch hints, which Playwright routing never sees.
 *   3. Playwright serviceWorkers: 'block' and a context route that lets
 *                 only http://127.0.0.1:{5055,8080,9099} through; every
 *                 other request is logged and aborted.
 *   4. Driver     a fresh context per identity, width and theme; no
 *                 reload of a signed-in page; a desktop user agent; and a
 *                 list of controls that are never tapped (FORBIDDEN_TAPS).
 *
 *   Verdict       any blocked request to a live Google or MavensFLY host
 *                 discards the whole run. GTM and font aborts are expected
 *                 and only counted. The Firestore SDK's own connectivity
 *                 test image (isConnectivityProbe, one exact URL) is
 *                 aborted too and counted per frame as a 'probe'. The Auth
 *                 emulator's banner must be on the page after every sign-in.
 *
 * The node side gets the same treatment: localFetch() refuses any URL
 * that is not one of the three local ports.
 */

import nodeFs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

/** The only origins the browser and the driver may reach. */
export const ALLOWED_HOSTS = Object.freeze([
  '127.0.0.1:5055', // static build + SAMPLE API stub (stub.mjs)
  '127.0.0.1:8080', // Firestore emulator
  '127.0.0.1:9099', // Auth emulator
]);

/** Chromium launch arguments (layer 2). */
export const CHROMIUM_ARGS = Object.freeze([
  '--no-proxy-server',
  '--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE 127.0.0.1',
  '--no-sandbox',
  '--lang=en-US',
  '--enable-unsafe-swiftshader',
  // Background chatter Chromium may start on its own; none of it is
  // needed and all of it would only show up as blocked noise.
  '--disable-background-networking',
  '--disable-component-update',
  '--disable-domain-reliability',
  '--disable-sync',
  '--no-first-run',
  '--no-default-browser-check',
  '--metrics-recording-only',
]);

/**
 * Controls the driver must never tap (layer 4). Matched against the
 * requested label and against every line of the tapped node's own
 * aria-label. "Approve" is allowed only while the confirm dialog is NOT
 * open: it opens the confirm; the confirm's own "Approve" would write.
 */
export const FORBIDDEN_TAPS = Object.freeze([
  'Forgot password?', // admin_screen.dart:470, live Auth before sign-in
  'Preview / open live page', // admin_marketing.dart:326-330
  'Send to vendors now', // admin_hotel_desk.dart:3516, writes at once
  'Save',
  'Save draft', // admin_marketing.dart:1540
  'Saving…',
  'Delete',
  'Copy report',
]);

/** Throws if [label] (or the confirm-dialog context) makes a tap unsafe. */
export function assertTapAllowed(label, pageTextNow = '') {
  const l = String(label).trim();
  if (FORBIDDEN_TAPS.includes(l) || /^Save\b/.test(l) || /^Send .* now$/.test(l)) {
    throw new Error(`guard: refusing to tap "${l}" (forbidden control)`);
  }
  if (l === 'Approve' && pageTextNow.includes('Approve this quotation?')) {
    throw new Error('guard: refusing to tap "Approve" while the approve ' +
      'confirm is open (admin_hotel_desk.dart:4492-4555 writes)');
  }
}

/** True for a tapped node whose own label is a forbidden control. */
export function isForbiddenTarget(targetLabel) {
  const lines = String(targetLabel || '').split('\n').map((s) => s.trim());
  return lines.some((x) => FORBIDDEN_TAPS.includes(x) || /^Send .* now$/.test(x));
}

// ── Node side ──────────────────────────────────────────────────────────

/** Throws unless [url] is http to one of the three local ports. */
export function assertLocalUrl(url) {
  const u = new URL(url);
  if (u.protocol !== 'http:' || !ALLOWED_HOSTS.includes(u.host)) {
    throw new Error(`guard: the driver may only call ${ALLOWED_HOSTS.join(', ')}; refused ${u.origin}`);
  }
  return u;
}

/**
 * fetch() that can only reach the three local ports. Redirects are an
 * error: a local service answering 3xx must never carry the driver's own
 * request (with 'Bearer owner', an ID token or a password) to another host.
 */
export async function localFetch(url, init) {
  assertLocalUrl(url);
  return fetch(url, { ...init, redirect: 'error' });
}

/** Environment checks for the driver process itself (layer 6 of the study). */
export function assertProcessEnv() {
  const problems = [];
  for (const k of ['GOOGLE_APPLICATION_CREDENTIALS', 'FIREBASE_TOKEN', 'CLOUDSDK_AUTH_ACCESS_TOKEN']) {
    if (process.env[k]) problems.push(`${k} is set; run with env -u ${k}`);
  }
  const fs = process.env.FIRESTORE_EMULATOR_HOST;
  const au = process.env.FIREBASE_AUTH_EMULATOR_HOST;
  if (fs !== '127.0.0.1:8080') {
    problems.push(`FIRESTORE_EMULATOR_HOST is ${JSON.stringify(fs)}, expected "127.0.0.1:8080" ` +
      '(run inside: firebase emulators:exec --only firestore,auth --project mavensfly)');
  }
  if (au !== '127.0.0.1:9099') {
    problems.push(`FIREBASE_AUTH_EMULATOR_HOST is ${JSON.stringify(au)}, expected "127.0.0.1:9099"`);
  }
  const proj = process.env.GCLOUD_PROJECT;
  if (proj && proj !== 'mavensfly') {
    problems.push(`GCLOUD_PROJECT is ${proj}; the build's project id is mavensfly`);
  }
  // Cached sign-ins that firebase-tools or firebase-admin could pick up.
  // Only their presence is checked; nothing is read out or logged. Run the
  // emulators with XDG_CONFIG_HOME and CLOUDSDK_CONFIG pointing at fresh
  // empty folders (keep HOME, so ~/.cache still holds the emulator jar).
  const home = os.homedir();
  const xdg = process.env.XDG_CONFIG_HOME || path.join(home, '.config');
  const configstore = path.join(xdg, 'configstore', 'firebase-tools.json');
  try {
    if (nodeFs.existsSync(configstore)) {
      const j = JSON.parse(nodeFs.readFileSync(configstore, 'utf8'));
      if (j && (j.tokens || j.user)) {
        problems.push(`a cached firebase login exists (${configstore}); run with XDG_CONFIG_HOME=$(mktemp -d)`);
      }
    }
  } catch {
    problems.push(`${configstore} exists but cannot be read; run with XDG_CONFIG_HOME=$(mktemp -d)`);
  }
  const gcloudDir = process.env.CLOUDSDK_CONFIG || path.join(xdg, 'gcloud');
  for (const f of ['application_default_credentials.json', 'credentials.db', 'access_tokens.db']) {
    const p = path.join(gcloudDir, f);
    if (nodeFs.existsSync(p)) problems.push(`cached Google credentials exist (${p}); run with CLOUDSDK_CONFIG=$(mktemp -d)`);
  }
  const homeAdc = path.join(home, '.config', 'gcloud', 'application_default_credentials.json');
  if (nodeFs.existsSync(homeAdc)) {
    problems.push(`Application Default Credentials exist (${homeAdc}); the firebase-admin fallback could load them`);
  }
  return problems;
}

// ── Browser side ───────────────────────────────────────────────────────

/** Launch options: layer 2, and no proxy variables handed to Chromium. */
export function launchOptions() {
  const env = { ...process.env };
  for (const k of Object.keys(env)) {
    if (/^(https?|all|no)_proxy$/i.test(k)) delete env[k];
  }
  return { args: [...CHROMIUM_ARGS], env, headless: true };
}

/**
 * Context options for one (width, theme, motion) pass. A plain viewport
 * and an explicit desktop setting, never a device descriptor: a mobile,
 * Safari or iOS user agent makes the Auth SDK load the live authDomain
 * iframe at start-up (browser-route.md 1.2 iii).
 */
export function contextOptions(pass) {
  return {
    viewport: { width: pass.w, height: pass.h },
    deviceScaleFactor: pass.dpr,
    isMobile: false,
    hasTouch: false,
    locale: 'en-US',
    timezoneId: 'Asia/Karachi',
    serviceWorkers: 'block',
    reducedMotion: pass.rm ? 'reduce' : 'no-preference',
    colorScheme: 'light',
    acceptDownloads: false,
    bypassCSP: false,
  };
}

/** Hides the Auth emulator banner without removing it (the assertion still sees it). */
export const BANNER_HIDE_CSS =
  '.firebase-emulator-warning{display:none!important}';

/** Init scripts: the console theme and the banner style. */
export async function installInitScripts(context, { dark }) {
  await context.addInitScript(({ dark, css }) => {
    try { localStorage.setItem('mf.console.dark', dark ? '1' : '0'); } catch (_) {}
    const add = () => {
      if (document.getElementById('__shots_banner_hide')) return;
      const s = document.createElement('style');
      s.id = '__shots_banner_hide';
      s.textContent = css;
      (document.head || document.documentElement).appendChild(s);
    };
    if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', add);
    else add();
  }, { dark, css: BANNER_HIDE_CSS });
}

// Wider than plan S9's list (reviewed 4 Dec): every Google or Firebase host
// that can act for the project, the Auth SDK's helpers (apis.google.com,
// accounts.google.com, reCAPTCHA on www.google.com and www.gstatic.com)
// included. Nothing legitimate in build/web-shots asks for www.gstatic.com:
// the Firebase SDK is vendored and canvaskit is local. Mirrored in
// tool/shots/build_index.mjs LIVE_HOSTS.
const LIVE_HOST_RES = [
  /(^|\.)googleapis\.com$/i,
  /(^|\.)firebaseapp\.com$/i,
  /(^|\.)web\.app$/i,
  /mavensflytravel\.com$/i,
  /(^|\.)firebaseio\.com$/i,
  /(^|\.)google\.com$/i,
  /^www\.gstatic\.com$/i,
  /(^|\.)appspot\.com$/i,
  /(^|\.)firebasestorage\.app$/i,
  /(^|\.)run\.app$/i,
  /(^|\.)cloudfunctions\.net$/i,
];
const EXPECTED_HOST_RES = [
  /(^|\.)googletagmanager\.com$/i,
  /(^|\.)google-analytics\.com$/i,
  /^fonts\.gstatic\.com$/i,
  /^fonts\.googleapis\.com$/i, // also matches LIVE googleapis; handled first below
];

/**
 * The Firestore SDK's own connectivity test. When a WebChannel request
 * fails with a network error ("Error code 2"), the transport loads this one
 * image to ask "is the internet there at all?" (vendored
 * vendor/firebase/firebase-firestore-pipelines.js, function R:
 * `new T(i||"//www.google.com/images/cleardot.gif")`, loaded with
 * `new Image()`). The SDK has no option to change or switch it off, so the
 * "connection lost" frame (context.setOffline, browser-route.md 2.2)
 * cannot be taken without it. It carries no project id, token, cookie or
 * data: just a random `zx` cache-buster. It is still aborted and logged
 * like every other request (and the resolver rule maps the name to
 * NOTFOUND); the verdict counts it per frame as 'probe' instead of
 * discarding the run. Only this exact URL shape, as a GET image request,
 * qualifies: anything else on google.com stays 'live'. (First Route C
 * trial, 4 Dec: 9 attempts, all during 37-settings--connection-lost.)
 */
const CONNECTIVITY_PROBE_RE = /^https?:\/\/www\.google\.com\/images\/cleardot\.gif(\?zx=[a-z0-9]+)?$/i;
export function isConnectivityProbe(url, method, resourceType) {
  return method === 'GET' && resourceType === 'image' && CONNECTIVITY_PROBE_RE.test(String(url));
}

/**
 * 'live' discards the run; 'expected' is only counted; 'other' is counted
 * and reported. ('probe' is decided by the route handler, which knows the
 * method and resource type: see isConnectivityProbe.)
 */
export function classifyBlocked(url) {
  let u;
  try { u = new URL(url); } catch { return 'other'; }
  const host = u.hostname;
  if (host === 'fonts.googleapis.com' || host === 'fonts.gstatic.com') return 'expected';
  if (LIVE_HOST_RES.some((re) => re.test(host))) return 'live';
  if (EXPECTED_HOST_RES.some((re) => re.test(host))) return 'expected';
  return 'other';
}

/** One network log for the whole run, with the frame or step in progress. */
export function createNetLog() {
  return {
    current: 'startup',
    blocked: [], // {url, host, kind, resourceType, method, at, during, context}
    allowedByHost: {}, // host -> count
    authEmulatorRequests: 0,
    websocketsBlocked: [],
    popups: [],
  };
}

function isAllowed(urlString) {
  let u;
  try { u = new URL(urlString); } catch { return false; }
  return u.protocol === 'http:' && ALLOWED_HOSTS.includes(u.host);
}

/** Layer 3 on one context: route allow-list, websocket allow-list, request counts. */
export async function installContextGuards(context, netlog, contextName) {
  await context.route('**/*', async (route) => {
    const req = route.request();
    const url = req.url();
    if (isAllowed(url)) return route.continue();
    let host = '';
    try { host = new URL(url).host; } catch {}
    netlog.blocked.push({
      url: url.slice(0, 300), host,
      kind: isConnectivityProbe(url, req.method(), req.resourceType()) ? 'probe' : classifyBlocked(url),
      resourceType: req.resourceType(), method: req.method(),
      at: new Date().toISOString(), during: netlog.current, context: contextName,
    });
    return route.abort('blockedbyclient');
  });
  // Fail closed: without routeWebSocket a WebSocket to an IP literal would
  // pass the resolver rule unseen.
  if (typeof context.routeWebSocket !== 'function') {
    throw new GuardError('this Playwright has no context.routeWebSocket (needs 1.48 or later); refusing to run');
  }
  {
    await context.routeWebSocket(/.*/, (ws) => {
      const url = ws.url();
      let host = '';
      try { host = new URL(url.replace(/^ws/, 'http')).host; } catch {}
      if (ALLOWED_HOSTS.includes(host)) { ws.connectToServer(); return; }
      netlog.websocketsBlocked.push({ url: url.slice(0, 300), host, during: netlog.current, context: contextName });
      netlog.blocked.push({
        url: url.slice(0, 300), host, kind: classifyBlocked(url.replace(/^ws/, 'http')),
        resourceType: 'websocket', method: 'GET', at: new Date().toISOString(),
        during: netlog.current, context: contextName,
      });
      ws.close();
    });
  }
  context.on('request', (req) => {
    const url = req.url();
    if (!isAllowed(url)) {
      // A route handler sees only the first request of a redirect chain.
      // A redirect from an allowed origin to any other host escaped the
      // route: record it as live, so the verdict discards the run.
      if (req.redirectedFrom()) {
        let host = '';
        try { host = new URL(url).host; } catch {}
        netlog.blocked.push({
          url: url.slice(0, 300), host, kind: 'live', escaped: true,
          resourceType: req.resourceType(), method: req.method(),
          at: new Date().toISOString(), during: netlog.current, context: contextName,
        });
      }
      return;
    }
    const host = new URL(url).host;
    netlog.allowedByHost[host] = (netlog.allowedByHost[host] || 0) + 1;
    if (host === '127.0.0.1:9099') netlog.authEmulatorRequests++;
  });
  context.on('page', (p) => {
    // A second page in a context is a popup (a link or window.open). It
    // stays under the same route, but nothing the driver does opens one.
    p.on('popup', async (pop) => {
      netlog.popups.push({ url: pop.url(), during: netlog.current, context: contextName });
      await pop.close().catch(() => {});
    });
  });
}

/** Layer 4: refuses a non-desktop or Safari-like user agent. */
export async function assertDesktopUA(page) {
  const ua = await page.evaluate(() => navigator.userAgent);
  const bad = /(iphone|ipad|ipod|android|mobile|blackberry|iemobile|webos|opera mini|crios|fxios)/i.test(ua) ||
    !/Chrome\//.test(ua);
  if (bad) throw new GuardError(`non-desktop user agent: ${ua}`);
  return ua;
}

/**
 * Proof that connectAuthEmulator ran: the vendored firebase-auth.js
 * appends <p class="firebase-emulator-warning"> (emitEmulatorWarning)
 * when the emulator is wired, and the sign-in went to 127.0.0.1:9099.
 */
export async function assertEmulatorBanner(page, netlog, authRequestsBefore) {
  const deadline = Date.now() + 5000;
  let present = false;
  while (Date.now() < deadline) {
    present = await page.evaluate(() => !!document.querySelector('p.firebase-emulator-warning'));
    if (present) break;
    await page.waitForTimeout(250);
  }
  const authCalls = netlog.authEmulatorRequests - (authRequestsBefore || 0);
  if (!present) throw new GuardError('the Auth emulator banner is absent after sign-in');
  if (authCalls < 1) throw new GuardError('no request reached the Auth emulator during sign-in');
  return { banner: true, authEmulatorRequests: authCalls };
}

/** The run's verdict over the whole network log. */
export function verdict(netlog) {
  const live = netlog.blocked.filter((b) => b.kind === 'live');
  const expected = netlog.blocked.filter((b) => b.kind === 'expected');
  const other = netlog.blocked.filter((b) => b.kind === 'other');
  const probes = netlog.blocked.filter((b) => b.kind === 'probe');
  const byHost = {};
  for (const b of netlog.blocked) {
    const k = `${b.kind}:${b.host}`;
    byHost[k] = (byHost[k] || 0) + 1;
  }
  const probeFrames = {};
  for (const b of probes) probeFrames[b.during] = (probeFrames[b.during] || 0) + 1;
  return {
    ok: live.length === 0,
    live_attempts: live.length,
    live: live.slice(0, 50),
    expected_count: expected.length,
    other_count: other.length,
    other: other.slice(0, 50),
    connectivity_probes: probes.length,
    connectivity_probe_url: probes.length ? 'http(s)://www.google.com/images/cleardot.gif?zx=… (Firestore SDK network test; aborted)' : null,
    connectivity_probe_frames: probeFrames,
    blocked_by_host: byHost,
    allowed_by_host: netlog.allowedByHost,
    websockets_blocked: netlog.websocketsBlocked.length,
    popups: netlog.popups,
  };
}

/** A failure that discards the run (exit 2). */
export class GuardError extends Error {
  constructor(msg) { super(`guard: ${msg}`); this.name = 'GuardError'; }
}
