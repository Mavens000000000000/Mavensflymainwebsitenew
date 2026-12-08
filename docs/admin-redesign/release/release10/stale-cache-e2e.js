// Release 10 proof: an old main.dart.js held in the browser cache meets
// new part files after an update, exactly as on the live site (Cloudflare
// gives every .js a 4-hour browser lifetime: max-age=14400). Serves local
// release builds and switches between them in the middle of a visit.
//   A0 = release 9 as live (no self-repair), B = the fix, C = the fix with
//   one visible change ("[TEST BUILD C]") standing in for a later update.
// Nothing leaves this machine: every outside request is blocked.
const http = require('http'); const fs = require('fs'); const path = require('path');
const crypto = require('crypto');
const { chromium } = require('playwright');

const E = process.argv[2]; const OUT = path.join(E, process.env.OUTDIR || 'out'); fs.mkdirSync(OUT, { recursive: true });
const only = process.argv[3] || '';
const TYPES = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.mjs': 'text/javascript', '.json': 'application/json', '.wasm': 'application/wasm', '.ttf': 'font/ttf', '.otf': 'font/otf', '.woff2': 'font/woff2', '.png': 'image/png', '.svg': 'image/svg+xml', '.webp': 'image/webp', '.jpg': 'image/jpeg', '.css': 'text/css', '.ico': 'image/x-icon', '.bin': 'application/octet-stream', '.frag': 'application/octet-stream', '.txt': 'text/plain', '.xml': 'application/xml' };
const state = { root: 'B', mainFrom: null, down: false, p404: null };
let log = [];
const etags = new Map();
function etagOf(f) {
  if (!etags.has(f)) etags.set(f, 'W/"' + crypto.createHash('sha1').update(fs.readFileSync(f)).digest('hex').slice(0, 16) + '"');
  return etags.get(f);
}
const server = http.createServer((req, res) => {
  if (state.down) { req.socket.destroy(); return; }
  const url = req.url; const p = decodeURIComponent(url.split('?')[0]).replace(/\.\./g, '_');
  if (state.p404 && p === '/main.dart.js' && /no-cache/.test(req.headers['cache-control'] || '')) state.p404 = null;
  if (state.warmParts && /^\/main\.dart\.js_\d+\.part\.js$/.test(p)) {
    if (state.warming) state.warmParts.add(p);
    else if (state.p404 === 'auto' && !state.warmParts.has(p)) state.p404 = p;
  }
  if (state.p404 && p === state.p404) { log.push({ url, root: state.root, status: 404 }); res.writeHead(404); return res.end(); }
  let rootName = state.root;
  if (state.mainFrom && (p === '/main.dart.js' || p === '/flutter_bootstrap.js')) rootName = state.mainFrom;
  const ROOT = path.join(E, rootName);
  let f = path.join(ROOT, p);
  if (!path.extname(p) || !fs.existsSync(f) || fs.statSync(f).isDirectory()) {
    if (path.extname(p)) { log.push({ url, root: rootName, status: 404 }); res.writeHead(404); return res.end(); }
    f = path.join(ROOT, 'index.html');
  }
  const ext = path.extname(f); const tag = etagOf(f);
  const headers = { 'content-type': TYPES[ext] || 'application/octet-stream', etag: tag, 'last-modified': fs.statSync(f).mtime.toUTCString() };
  if (ext === '.js' || ext === '.mjs') headers['cache-control'] = 'max-age=14400, must-revalidate'; // as Cloudflare sends it
  else if (ext === '.html') headers['cache-control'] = 'no-cache';
  else if (p.startsWith('/canvaskit/')) headers['cache-control'] = 'public, max-age=31536000, immutable';
  else headers['cache-control'] = 'public, max-age=86400, must-revalidate';
  const entry = { url, root: rootName, reqCache: req.headers['cache-control'] || '', cond: !!req.headers['if-none-match'] };
  if (req.headers['if-none-match'] === tag) { entry.status = 304; log.push(entry); res.writeHead(304, headers); return res.end(); }
  entry.status = 200; log.push(entry);
  res.writeHead(200, headers); fs.createReadStream(f).pipe(res);
});

const results = []; let base;
function note(name, ok, detail) { results.push({ name, ok, detail }); console.log((ok ? 'PASS ' : 'FAIL ') + name + (detail ? ' :: ' + detail : '')); }

async function newPage(browser) {
  const W = Number(process.env.VW || 1280), H = Number(process.env.VH || 800);
  const ctx = await browser.newContext({ viewport: { width: W, height: H }, deviceScaleFactor: process.env.VW ? 2 : 1 });
  const page = await ctx.newPage();
  // No page.route here: request interception turns the HTTP cache off,
  // and the cache is the whole point. Outside hosts are blocked at name
  // resolution instead (see the launch arguments).
  // Record every text Flutter draws (CanvasKit paragraphs): per page load in
  // window.__texts, and across all page loads of this tab in allTexts.
  const allTexts = [];
  await page.exposeBinding('__mfText', (_src, t) => { allTexts.push(t); });
  await page.addInitScript(() => {
    let ck; window.__texts = [];
    Object.defineProperty(window, 'flutterCanvasKit', { configurable: true, get() { return ck; }, set(v) { ck = v; try {
      const P = v.ParagraphBuilder; const orig = P.prototype.addText;
      P.prototype.addText = function (t) { try { window.__texts.push(String(t)); window.__mfText(String(t)); } catch (e) {} return orig.apply(this, arguments); };
    } catch (e) {} } });
  });
  const loads = []; page.on('load', () => loads.push(page.url()));
  const consoleLines = []; page.on('console', m => consoleLines.push(m.type() + ': ' + m.text().slice(0, 300)));
  return { ctx, page, loads, consoleLines, allTexts };
}
async function texts(page) { try { return await page.evaluate(() => (window.__texts || []).join('\n')); } catch (e) { return ''; } }
async function waitFor(page, pred, ms) {
  const end = Date.now() + ms;
  while (Date.now() < end) { const t = await texts(page); if (pred(t)) return t; await page.waitForTimeout(500); }
  return null;
}
const hasConsole = t => t.includes('Sales & Operations');
const hasMarker = t => t.includes('[TEST BUILD C]');
const hasError = t => t.includes('failed to load');
const bootDone = t => t.length > 0;

async function scenario1(browser) { // the fix itself: B cached, C live
  const { ctx, page, loads, consoleLines, allTexts } = await newPage(browser);
  state.root = 'B'; state.mainFrom = null; log = [];
  await page.goto(base + '/', { waitUntil: 'load' });
  const warm = await waitFor(page, bootDone, 60000);
  note('S1 home opens on build B', !!warm);
  state.root = 'C'; log = [];
  await page.goto(base + '/admin', { waitUntil: 'load' });
  const t = await waitFor(page, x => hasConsole(x) && hasMarker(x), 90000);
  await page.waitForTimeout(3000);
  await page.screenshot({ path: path.join(OUT, 's1-console-after-repair.png') });
  const fresh = log.filter(e => /no-cache/.test(e.reqCache)).map(e => e.url);
  const firstFresh = log.findIndex(x => /no-cache/.test(x.reqCache));
  const before = firstFresh < 0 ? log : log.slice(0, firstFresh);
  const mainFromCache = !before.some(e => e.url === '/main.dart.js');
  note('S1 console opens on build C after one automatic reload', !!t && loads.length === 3, `loads=${loads.length} (home, admin, 1 reload)`);
  note('S1 the old main.dart.js was really used first (came from the browser cache)', mainFromCache);
  note('S1 the start-up files were downloaded fresh', fresh.includes('/main.dart.js') && fresh.includes('/flutter_bootstrap.js'), fresh.join(' '));
  note('S1 error screen never drawn, on any page load', !allTexts.some(hasError), `${allTexts.length} texts drawn in all`);
  const retries = log.filter(e => /dart2jsRetry=3/.test(e.url)).map(e => e.url);
  note('S1 the stale mix really happened (dart2js retried to the end)', retries.length > 0, retries.join(' '));
  fs.writeFileSync(path.join(OUT, 's1-log.json'), JSON.stringify({ loads, log, console: consoleLines }, null, 1));
  await ctx.close();
}

async function scenario1b(browser) { // the same on a public page
  const { ctx, page, loads, allTexts } = await newPage(browser);
  state.root = 'B'; state.mainFrom = null; log = [];
  await page.goto(base + '/admin', { waitUntil: 'load' });
  note('S1b console opens on build B', !!(await waitFor(page, hasConsole, 60000)));
  state.root = 'C'; log = [];
  await page.goto(base + '/hotels', { waitUntil: 'load' });
  const t = await waitFor(page, x => x.length > 0 && !hasError(x) && loads.length >= 3, 90000);
  await page.waitForTimeout(4000);
  const all = await texts(page);
  await page.screenshot({ path: path.join(OUT, 's1b-hotels-after-repair.png') });
  const retries = log.filter(e => /dart2jsRetry=3/.test(e.url)).length;
  note('S1b public page /hotels repairs itself the same way, no error drawn', !!t && !hasError(all) && !allTexts.some(hasError) && loads.length === 3, `loads=${loads.length} retries=${retries}`);
  await ctx.close();
}

async function scenario2(browser) { // a mix that never goes away: no loop
  const { ctx, page, loads } = await newPage(browser);
  state.root = 'C'; state.mainFrom = 'B'; log = [];
  await page.goto(base + '/admin', { waitUntil: 'load' });
  const t = await waitFor(page, hasError, 90000);
  await page.waitForTimeout(20000);
  await page.screenshot({ path: path.join(OUT, 's2-error-after-one-reload.png') });
  note('S2 permanent mix: one automatic reload, then the error with Try again', !!t && loads.length === 2 && (await texts(page)).includes('Try again'), `loads=${loads.length}`);
  // Try again via the accessibility tree.
  await page.evaluate(() => { const p = document.querySelector('flt-semantics-placeholder'); if (p) p.click(); });
  await page.waitForTimeout(1500);
  const btn = page.getByRole('button', { name: /Try again/ });
  const n = await btn.count();
  if (n) await btn.first().click();
  const t2 = await waitFor(page, x => hasError(x) && loads.length === 3, 90000);
  await page.waitForTimeout(20000);
  note('S2 Try again forces one more reload, then stops', n > 0 && !!t2 && loads.length === 3, `buttons=${n} loads=${loads.length}`);
  // Offline: Try again cannot download anything, so the page stays.
  await page.evaluate(() => { const p = document.querySelector('flt-semantics-placeholder'); if (p) p.click(); });
  await page.waitForTimeout(1500);
  state.down = true;
  const btn2 = page.getByRole('button', { name: /Try again/ });
  const n2 = await btn2.count();
  if (n2) await btn2.first().click();
  await page.waitForTimeout(15000);
  const still = hasError(await texts(page));
  await page.screenshot({ path: path.join(OUT, 's3-offline-try-again.png') });
  note('S3 offline Try again: no reload, the error stays readable', n2 > 0 && loads.length === 3 && still, `buttons=${n2} loads=${loads.length}`);
  state.down = false; state.mainFrom = null;
  await ctx.close();
}

async function scenario4(browser) { // release 9 cached, this release live
  const { ctx, page, loads } = await newPage(browser);
  const OLD = process.env.OLD || 'A0', NEW = process.env.NEW || 'B';
  state.root = OLD; state.mainFrom = null; log = [];
  await page.goto(base + '/', { waitUntil: 'load' });
  note(`S4 home opens on release 9 (${OLD})`, !!(await waitFor(page, bootDone, 60000)));
  state.root = NEW; log = [];
  await page.goto(base + '/admin', { waitUntil: 'load' });
  const bar = page.locator('div[role=alert]');
  let seen = false;
  for (let i = 0; i < 120 && !seen; i++) { seen = (await bar.count()) > 0; if (!seen) await page.waitForTimeout(500); }
  await page.waitForTimeout(1500);
  await page.screenshot({ path: path.join(OUT, 's4-old-build-reload-bar.png') });
  const barText = seen ? await bar.innerText() : '';
  note('S4 release 9 in the cache: the page shows the Reload bar', seen && /MavensFly was updated/.test(barText), barText.replace(/\s+/g, ' '));
  if (seen) await bar.getByRole('button', { name: 'Reload' }).click();
  const t = await waitFor(page, x => hasConsole(x) && loads.length === 3, 90000);
  await page.waitForTimeout(3000);
  await page.screenshot({ path: path.join(OUT, 's4-console-after-reload.png') });
  note('S4 one press of Reload opens the console on the new build', !!t && (await bar.count()) === 0 && !hasError(await texts(page)), `loads=${loads.length}`);
  await ctx.close();
}

async function scenario5(browser) { // normal visits: nothing extra happens
  const { ctx, page, loads } = await newPage(browser);
  state.root = 'C'; state.mainFrom = null; log = [];
  await page.goto(base + '/', { waitUntil: 'load' });
  await waitFor(page, bootDone, 60000);
  await page.goto(base + '/admin', { waitUntil: 'load' });
  const t = await waitFor(page, x => hasConsole(x) && hasMarker(x), 60000);
  await page.goto(base + '/hotels', { waitUntil: 'load' });
  await page.waitForTimeout(8000);
  const mains = log.filter(e => e.url === '/main.dart.js').length;
  const fresh = log.filter(e => /no-cache/.test(e.reqCache)).length;
  const bar = await page.locator('div[role=alert]').count();
  note('S5 normal visits: no reload, no fresh downloads, no bar', !!t && loads.length === 3 && mains === 1 && fresh === 0 && bar === 0 && !hasError(await texts(page)), `loads=${loads.length} main.dart.js requests=${mains} fresh=${fresh} bar=${bar}`);
  await ctx.close();
}

async function scenario6(browser) { // storage blocked: never an automatic reload
  const { ctx, page, loads } = await newPage(browser);
  await page.addInitScript(() => {
    Object.defineProperty(window, 'sessionStorage', { configurable: true, get() { throw new Error('SecurityError: storage blocked'); } });
  });
  state.root = 'C'; state.mainFrom = 'B'; log = [];
  await page.goto(base + '/admin', { waitUntil: 'load' });
  const t = await waitFor(page, hasError, 90000);
  await page.waitForTimeout(15000);
  note('S6 storage blocked + permanent mix: no automatic reload, the error shows', !!t && loads.length === 1, `loads=${loads.length}`);
  await page.evaluate(() => { const p = document.querySelector('flt-semantics-placeholder'); if (p) p.click(); });
  await page.waitForTimeout(1500);
  const btn = page.getByRole('button', { name: /Try again/ });
  const n = await btn.count();
  if (n) await btn.first().click();
  const t2 = await waitFor(page, x => hasError(x) && loads.length === 2, 90000);
  await page.waitForTimeout(20000);
  note('S6 Try again still works once, then no loop', n > 0 && !!t2 && loads.length === 2, `buttons=${n} loads=${loads.length}`);
  state.mainFrom = null;
  await ctx.close();
}

async function scenario7(browser) { // a part file the server no longer has (404)
  const { ctx, page, loads, allTexts } = await newPage(browser);
  const ROOT7 = process.env.S7ROOT || 'B';
  state.root = ROOT7; state.mainFrom = null; state.p404 = null; log = [];
  state.warmParts = new Set(); state.warming = true;
  await page.goto(base + '/', { waitUntil: 'load' });
  note(`S7 home opens on build ${ROOT7}`, !!(await waitFor(page, bootDone, 60000)));
  await page.waitForTimeout(2000);
  state.warming = false; state.p404 = process.env.S7ROOT ? 'auto' : '/main.dart.js_4.part.js'; log = [];
  await page.goto(base + '/admin', { waitUntil: 'load' });
  const t = await waitFor(page, x => hasConsole(x) && loads.length >= 3, 90000);
  await page.waitForTimeout(3000);
  const gone = (log.find(e => e.status === 404) || {}).url || '-';
  const n404 = log.filter(e => e.status === 404 && e.url.startsWith(gone.split('?')[0])).length;
  note('S7 a part file missing on the server (404) is repaired by itself, no error drawn', !!t && loads.length === 3 && n404 >= 4 && !allTexts.some(hasError), `loads=${loads.length} 404s=${n404} part=${gone}`);
  state.p404 = null; state.warmParts = null;
  await ctx.close();
}

(async () => {
  await new Promise(r => server.listen(0, '127.0.0.1', r));
  base = `http://127.0.0.1:${server.address().port}`;
  const browser = await chromium.launch({ args: ['--no-proxy-server', '--host-resolver-rules=MAP * ~NOTFOUND , EXCLUDE 127.0.0.1'] });
  const all = { scenario1, scenario1b, scenario2, scenario4, scenario5, scenario6, scenario7 };
  for (const [k, fn] of Object.entries(all)) {
    if (only && !only.split(',').includes(k)) continue;
    try { await fn(browser); } catch (e) { note(k + ' crashed', false, String(e).slice(0, 300)); }
  }
  await browser.close(); server.close();
  fs.writeFileSync(path.join(OUT, 'results.json'), JSON.stringify(results, null, 1));
  const bad = results.filter(r => !r.ok).length;
  console.log(`${results.length - bad} passed, ${bad} failed`);
  process.exit(bad ? 1 : 0);
})().catch(e => { console.error(e); process.exit(2); });
