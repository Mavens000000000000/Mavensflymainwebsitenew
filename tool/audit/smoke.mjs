// Does the RELEASE build actually say the right things?
//
// `flutter test` can prove `RequestStatus.track` excludes cancelled. It
// cannot prove the tracker screen asks for an MF-REQ- reference, because
// that string lives in a widget the unit tests never mount, in a bundle
// that is compiled, tree-shaken and deferred-split before a visitor sees
// it. This drives a real Chromium against the real release output and
// reads what a screen reader would read.
//
// It is READ ONLY. It never submits a form — the deployed app talks to
// the live Firestore, and a probe that files test requests puts junk in
// the owner's real pipeline and WhatsApps a real supplier.
//
//   flutter build web --release
//   node tool/audit/smoke.mjs
//
// Unlike the other probes here it serves the build itself, so there is no
// second terminal and no SPA-fallback flag to get wrong.
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { chromium } from '/opt/node22/lib/node_modules/playwright/index.mjs';

const ROOT = process.env.AUDIT_ROOT || 'build/web';
const BOOT_MS = Number(process.env.AUDIT_BOOT_MS || 28000);

const TYPES = {
  '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript',
  '.json': 'application/json', '.css': 'text/css', '.wasm': 'application/wasm',
  '.png': 'image/png', '.jpg': 'image/jpeg', '.svg': 'image/svg+xml',
  '.otf': 'font/otf', '.ttf': 'font/ttf', '.ico': 'image/x-icon',
  '.symbols': 'text/plain', '.bin': 'application/octet-stream',
};

if (!fs.existsSync(path.join(ROOT, 'index.html'))) {
  console.error(`no build at ${ROOT} — run: flutter build web --release`);
  process.exit(2);
}

// SPA fallback. The app is client-routed, so /track IS index.html; a 404
// there made the first run of this read as a broken application.
const server = http.createServer((req, res) => {
  const url = decodeURIComponent(new URL(req.url, 'http://x').pathname);
  let file = path.join(ROOT, url);
  if (!fs.existsSync(file) || fs.statSync(file).isDirectory()) {
    const asIndex = path.join(file, 'index.html');
    file = fs.existsSync(asIndex) ? asIndex : path.join(ROOT, 'index.html');
  }
  res.writeHead(200, {
    'Content-Type': TYPES[path.extname(file)] || 'application/octet-stream',
  });
  fs.createReadStream(file).pipe(res);
});
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const BASE = `http://127.0.0.1:${server.address().port}`;

let fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) console.log(`  ok    ${name}`);
  else {
    console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`);
    fail++;
  }
};

/// What each route must say, and what it must no longer say.
///
/// `reject` is the half that catches a half-finished rename: a string
/// removed from one screen and left on three others reads as done in a
/// diff and is obvious to a customer.
const PAGES = [
  {
    path: '/track',
    want: ['MF-REQ'],
    // Catches both the old chips (HR-…) and an old example (HR-260718-).
    // An earlier version of this list also rejected /e\.g\. HR-\d/, which
    // could never fire: that string is a TextField `hintText`, and
    // placeholder text on an empty field is not published to the
    // accessibility tree. It read as a second guard and was none.
    reject: [/\b[HTF]R-(?:…|\d)/],
    why: 'the tracker asks for the reference format we now issue',
  },
  { path: '/hotels', want: ['Request'], reject: [], why: 'hotel desk boots' },
  { path: '/contact', want: ['inquiry'], reject: [], why: 'contact form boots' },
  { path: '/', want: [], reject: [], why: 'home boots' },
];

const b = await chromium.launch({ args: ['--no-sandbox', '--lang=en-US'] });

for (const p of PAGES) {
  const ctx = await b.newContext({
    viewport: { width: 1440, height: 900 },
    reducedMotion: 'reduce',
    locale: 'en-US',
  });

  // ── The trap that cost the most here ────────────────────────────────
  // Google Fonts and Unsplash are unreachable from this sandbox, so they
  // are aborted rather than left to time out. But CanvasKit — the Flutter
  // RENDERER — also comes from gstatic.com unless the build passed
  // --no-web-resources-cdn. A blanket `*.gstatic.com` abort therefore
  // blocks the renderer, the page paints nothing, and the probe reports a
  // broken application with a straight face.
  //
  // The renderer is fulfilled from the local build instead: the same
  // files, byte for byte, that ship in build/web/canvaskit/.
  await ctx.route('**://www.gstatic.com/flutter-canvaskit/**', async (r) => {
    const rest = new URL(r.request().url()).pathname
      .split('/flutter-canvaskit/')[1] || '';
    // .../flutter-canvaskit/<sha>/chromium/canvaskit.js → chromium/canvaskit.js
    const local = path.join(ROOT, 'canvaskit',
        rest.split('/').slice(1).join('/'));
    if (!fs.existsSync(local)) return r.abort();
    await r.fulfill({
      status: 200,
      contentType: TYPES[path.extname(local)] || 'application/octet-stream',
      body: fs.readFileSync(local),
    });
  });
  await ctx.route('**://fonts.gstatic.com/**', (r) => r.abort());
  await ctx.route('**://fonts.googleapis.com/**', (r) => r.abort());
  await ctx.route('**://images.unsplash.com/**', (r) => r.abort());

  const page = await ctx.newPage();
  const errors = [];
  page.on('pageerror', (e) => {
    // "Failed to fetch" is the aborted CDN above, not the application.
    const s = String(e);
    if (!s.includes('Failed to fetch')) errors.push(s.slice(0, 160));
  });

  await page.goto(BASE + p.path,
      { waitUntil: 'domcontentloaded', timeout: 60000 });
  await page.waitForTimeout(BOOT_MS);
  // CanvasKit paints to a canvas: the accessibility tree is the only text
  // in the DOM. Clicking the placeholder turns it on.
  await page.evaluate(() => {
    document.querySelector('flt-semantics-placeholder')?.click();
  });
  await page.waitForTimeout(3000);
  const text = await page.evaluate(() => document.body.innerText || '');

  console.log(`\n── ${p.path} — ${p.why} ──`);
  check(`booted and exposed content (${text.length} chars)`, text.length > 50);
  for (const w of p.want) {
    check(`says "${w}"`, text.includes(w),
        text.slice(0, 400).replace(/\n+/g, ' | '));
  }
  for (const r of p.reject) {
    check(`no longer says ${r}`, !r.test(text));
  }
  check('no uncaught application errors', errors.length === 0,
      errors.join('\n        '));
  await ctx.close();
}

await b.close();
server.close();
console.log(fail ? `\n${fail} failed` : '\nall checks passed');
process.exit(fail ? 1 : 0);
