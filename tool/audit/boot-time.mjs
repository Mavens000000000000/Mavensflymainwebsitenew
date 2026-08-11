/**
 * Time-to-first-frame for the home route, measured, not estimated.
 *
 * Serves build/web locally, opens Chromium, and records:
 *   - ttff: navigation → Flutter's own `flutter-first-frame` event
 *   - fcp:  browser First Contentful Paint (the SEO fallback text)
 *   - transferred: bytes fetched before first frame, by type
 *
 * Local files + local CanvasKit, so the number isolates BUILD/BOOT cost
 * from network luck. Run twice and quote the second (warm) run when
 * comparing builds — the first run pays cold-start costs that are not
 * the application's.
 *
 *   node tool/audit/boot-time.mjs [route]
 */
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { chromium } from '/opt/node22/lib/node_modules/playwright/index.mjs';

const ROOT = 'build/web';
const ROUTE = process.argv[2] || '/';
const TYPES = { '.html': 'text/html', '.js': 'text/javascript',
  '.json': 'application/json', '.css': 'text/css', '.wasm': 'application/wasm',
  '.png': 'image/png', '.jpg': 'image/jpeg', '.svg': 'image/svg+xml',
  '.otf': 'font/otf', '.ttf': 'font/ttf', '.ico': 'image/x-icon',
  '.symbols': 'text/plain', '.bin': 'application/octet-stream' };

const site = http.createServer((req, res) => {
  const url = decodeURIComponent(new URL(req.url, 'http://x').pathname);
  let file = path.join(ROOT, url);
  if (!fs.existsSync(file) || fs.statSync(file).isDirectory()) {
    const i = path.join(file, 'index.html');
    file = fs.existsSync(i) ? i : path.join(ROOT, 'index.html');
  }
  res.writeHead(200, { 'Content-Type': TYPES[path.extname(file)] || 'application/octet-stream' });
  fs.createReadStream(file).pipe(res);
});
await new Promise((r) => site.listen(0, '127.0.0.1', r));
const BASE = `http://127.0.0.1:${site.address().port}`;

async function once(label) {
  const b = await chromium.launch({
    args: ['--no-sandbox', '--lang=en-US', '--enable-unsafe-swiftshader'] });
  const ctx = await b.newContext({ viewport: { width: 1440, height: 1000 }, locale: 'en-US' });
  await ctx.route('**://www.gstatic.com/flutter-canvaskit/**', async (r) => {
    const rest = new URL(r.request().url()).pathname.split('/flutter-canvaskit/')[1] || '';
    const local = path.join(ROOT, 'canvaskit', rest.split('/').slice(1).join('/'));
    if (!fs.existsSync(local)) return r.abort();
    await r.fulfill({ status: 200,
      contentType: TYPES[path.extname(local)] || 'application/octet-stream',
      body: fs.readFileSync(local) });
  });
  for (const c of ['fonts.gstatic.com', 'fonts.googleapis.com',
    'images.unsplash.com', 'www.gstatic.com/firebasejs',
    'firestore.googleapis.com', 'www.googletagmanager.com']) {
    await ctx.route(`**://${c}/**`, (r) => r.abort());
  }
  const page = await ctx.newPage();
  const bytes = { js: 0, wasm: 0, font: 0, other: 0, total: 0 };
  page.on('response', async (r) => {
    try {
      const n = (await r.body()).length;
      const u = r.url();
      const kind = u.endsWith('.js') ? 'js' : u.endsWith('.wasm') ? 'wasm'
        : /\.(ttf|otf|woff2?)/.test(u) ? 'font' : 'other';
      bytes[kind] += n; bytes.total += n;
    } catch { /* aborted */ }
  });
  await page.addInitScript(() => {
    window.__t0 = performance.now();
    window.addEventListener('flutter-first-frame',
      () => { window.__ttff = performance.now() - window.__t0; });
  });
  await page.goto(BASE + ROUTE, { waitUntil: 'domcontentloaded', timeout: 90000 });
  await page.waitForFunction('window.__ttff !== undefined', null, { timeout: 60000 })
    .catch(() => {});
  const ttff = await page.evaluate('window.__ttff');
  const fcp = await page.evaluate(() => {
    const e = performance.getEntriesByName('first-contentful-paint');
    return e.length ? e[0].startTime : null;
  });
  console.log(`  ${label}  first-frame ${ttff ? Math.round(ttff) : '??'}ms` +
    `  FCP ${fcp ? Math.round(fcp) : '??'}ms` +
    `  fetched ${(bytes.total / 1048576).toFixed(2)}MB` +
    ` (js ${(bytes.js / 1048576).toFixed(2)} wasm ${(bytes.wasm / 1048576).toFixed(2)}` +
    ` font ${(bytes.font / 1048576).toFixed(2)})`);
  await b.close();
  return ttff;
}

console.log(`route ${ROUTE}`);
await once('cold');
await once('warm');
site.close();
