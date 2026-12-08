// Renders the LIVE console files in a real browser without the browser ever
// talking to the live site: a local server hands the browser a copy of each
// file, fetched on demand from the live host with a plain GET (curl), and
// every other outside request (database, sign-in, analytics) is blocked.
// So this reads the live build, and nothing here can write anywhere.
const http = require('http');
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const { execFileSync } = require('child_process');
const { chromium } = require('playwright');

const LIVE = process.argv[2];            // e.g. https://admin.mavensflytravel.com
const OUT = process.argv[3];
const CACHE = path.join(OUT, 'live-files');
fs.mkdirSync(CACHE, { recursive: true });
const fetched = [];                       // [status, path, bytes, type]
const types = new Map();
const EXT = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.mjs': 'text/javascript', '.json': 'application/json', '.wasm': 'application/wasm', '.ttf': 'font/ttf', '.otf': 'font/otf', '.woff2': 'font/woff2', '.png': 'image/png', '.webp': 'image/webp', '.jpg': 'image/jpeg', '.svg': 'image/svg+xml', '.css': 'text/css', '.ico': 'image/x-icon', '.txt': 'text/plain', '.bin': 'application/octet-stream' };

function cacheFile(p) {
  const clean = p.replace(/\.\./g, '_');
  return path.extname(clean) ? path.join(CACHE, clean) : path.join(CACHE, '_pages', clean.replace(/\//g, '__') + '.html');
}
function pull(p) {
  const f = cacheFile(p);
  if (fs.existsSync(f)) return { f, status: 200 };
  fs.mkdirSync(path.dirname(f), { recursive: true });
  let meta = '';
  try {
    meta = execFileSync('curl', ['-sS', '-m', '90', '-o', f, '-w', '%{http_code} %{content_type}', LIVE + p], { encoding: 'utf8' });
  } catch (e) { fetched.push([0, p, 0, 'curl failed']); try { fs.unlinkSync(f); } catch (_) {} return { status: 502 }; }
  const status = parseInt(meta.split(' ')[0], 10);
  const type = meta.split(' ').slice(1).join(' ');
  const bytes = fs.existsSync(f) ? fs.statSync(f).size : 0;
  fetched.push([status, p, bytes, type]);
  if (status !== 200) { try { fs.unlinkSync(f); } catch (_) {} return { status }; }
  types.set(f, type);
  return { f, status };
}

const server = http.createServer((req, res) => {
  if (req.method !== 'GET' && req.method !== 'HEAD') { res.writeHead(405); return res.end(); }
  const p = decodeURIComponent(req.url.split('?')[0]);
  const r = pull(p);
  if (!r.f) { res.writeHead(r.status || 404); return res.end(); }
  res.writeHead(200, { 'content-type': types.get(r.f) || EXT[path.extname(r.f)] || 'application/octet-stream' });
  fs.createReadStream(r.f).pipe(res);
});

(async () => {
  await new Promise(r => server.listen(0, '127.0.0.1', r));
  const base = `http://127.0.0.1:${server.address().port}`;
  const browser = await chromium.launch();
  const report = { live: LIVE, runs: [] };
  for (const [name, w, h] of [['1440', 1440, 900], ['390', 390, 844]]) {
    const ctx = await browser.newContext({ viewport: { width: w, height: h }, deviceScaleFactor: 2 });
    const page = await ctx.newPage();
    const blocked = new Set(), blockedUrls = new Set(), errors = [];
    await page.route('**/*', route => {
      const u = route.request().url();
      if (u.startsWith(base) || u.startsWith('data:') || u.startsWith('blob:')) return route.continue();
      blocked.add(new URL(u).host); blockedUrls.add(route.request().method() + ' ' + u.split('?')[0].slice(0, 150));
      return route.abort();
    });
    page.on('console', m => { if (m.type() === 'error') errors.push(m.text().slice(0, 200)); });
    page.on('pageerror', e => errors.push('PAGEERROR ' + String(e).slice(0, 200)));
    await page.goto(base + '/admin', { waitUntil: 'load' });
    await page.waitForTimeout(20000);
    await page.screenshot({ path: path.join(OUT, `live-entrance-${name}.png`) });
    if (name === '1440') {
      // In this LOCAL copy only: open the CEO door's sign-in popup and type
      // (nothing is submitted, and the browser cannot reach the live site).
      await page.mouse.click(1086, 549);
      await page.waitForTimeout(2500);
      await page.screenshot({ path: path.join(OUT, `live-ceo-sign-in-${name}.png`) });
      await page.keyboard.type('sample@example.test');
      await page.waitForTimeout(800);
      await page.screenshot({ path: path.join(OUT, `live-ceo-sign-in-typed-${name}.png`) });
    } else {
      await page.mouse.wheel(0, 520);
      await page.waitForTimeout(1200);
      await page.screenshot({ path: path.join(OUT, `live-entrance-scrolled-${name}.png`) });
    }
    report.runs.push({ name, blocked: [...blocked], blockedUrls: [...blockedUrls].slice(0, 30), errors: errors.slice(0, 8) });
    await ctx.close();
  }
  await browser.close();
  server.close();
  report.files = fetched.map(([s, p, b, t]) => ({ status: s, path: p, bytes: b, type: t }));
  report.notOk = report.files.filter(x => x.status !== 200);
  const main = path.join(CACHE, 'main.dart.js');
  if (fs.existsSync(main)) report.mainSha256 = crypto.createHash('sha256').update(fs.readFileSync(main)).digest('hex');
  fs.writeFileSync(path.join(OUT, 'live-report.json'), JSON.stringify(report, null, 1));
  console.log(JSON.stringify({ runs: report.runs.map(r => ({ name: r.name, blockedUrls: r.blockedUrls })), fileCount: report.files.length, notOk: report.notOk, mainSha256: report.mainSha256 }, null, 1));
})().catch(e => { console.error(e); process.exit(1); });
