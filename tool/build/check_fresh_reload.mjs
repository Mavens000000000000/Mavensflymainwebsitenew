#!/usr/bin/env node
// The page's self-repair after a release must keep working.
//
// ── WHY ────────────────────────────────────────────────────────────────
//
// Cloudflare gives every .js file a 4-hour browser lifetime, so after a
// release a browser can run the OLD main.dart.js against NEW part files
// and the console showed "The console failed to load" (8 Dec 2026).
// window.mfFreshReload in web/index.html downloads the new start-up files
// past the browser cache and reloads once. Builds cached in browsers call
// it by name, so it must stay, with its signature, in every release.
//
// This runs the function exactly as written in web/index.html against a
// fake network and a fake clock: one reload when the downloads succeed,
// none offline or when main.dart.js fails (even while another download
// hangs), one at 30 s on a very slow link, at most one automatic reload
// per two minutes, none at all without storage, only this site's files.
//
// Run: node tool/build/check_fresh_reload.mjs [web/index.html]
import fs from 'node:fs';
import vm from 'node:vm';
const html = fs.readFileSync(process.argv[2] || 'web/index.html', 'utf8');
const start = html.indexOf('window.mfFreshReload = function (extra, force)');
const end = html.indexOf('\n      };', start) + '\n      };'.length;
if (start < 0 || end < start) { console.error('FRESH RELOAD CHECK FAILED: window.mfFreshReload(extra, force) is missing from web/index.html; builds cached in browsers call it'); process.exit(1); }
const src = html.slice(start, end);

function world({ storage = 'ok', responses = {} } = {}) {
  const w = { now: 1_000_000, timers: [], reloads: 0, fetched: [], store: {} };
  const ctx = {
    Promise, URL, Number, String, Date: { now: () => w.now },
    setTimeout: (fn, ms) => { w.timers.push({ at: w.now + ms, fn }); return w.timers.length; },
    document: { baseURI: 'https://admin.example.test/' },
    fetch: (u, init) => {
      w.fetched.push({ u, cache: init && init.cache });
      const key = u.replace('https://admin.example.test/', '');
      const r = responses[key] || 'ok';
      if (r === 'hang') return new Promise(() => {});
      if (r === 'fail') return Promise.reject(new TypeError('Failed to fetch'));
      if (r === 'slow') return new Promise(res => ctx.setTimeout(() => res({ ok: true, arrayBuffer: () => Promise.resolve(new ArrayBuffer(1)) }), 40000));
      if (r === '404') return Promise.resolve({ ok: false, arrayBuffer: () => Promise.resolve(new ArrayBuffer(0)) });
      return Promise.resolve({ ok: true, arrayBuffer: () => Promise.resolve(new ArrayBuffer(1)) });
    },
  };
  const ss = {
    getItem: k => { if (storage === 'throws') throw new Error('SecurityError'); return k in w.store ? w.store[k] : null; },
    setItem: (k, v) => { if (storage === 'throws' || storage === 'setThrows') throw new Error('QuotaExceededError'); w.store[k] = v; },
  };
  ctx.window = { location: { origin: 'https://admin.example.test', href: 'https://admin.example.test/admin', reload: () => { w.reloads++; } } };
  Object.defineProperty(ctx.window, 'sessionStorage', { get() { if (storage === 'throws') throw new Error('SecurityError'); return ss; } });
  vm.createContext(ctx);
  vm.runInContext(src, ctx);
  w.call = (extra, force) => ctx.window.mfFreshReload(extra, force);
  w.flush = async () => { for (let i = 0; i < 20; i++) await Promise.resolve(); };
  w.advance = async ms => {
    const until = w.now + ms;
    for (;;) {
      await w.flush();
      w.timers.sort((a, b) => a.at - b.at);
      const t = w.timers.find(x => !x.done && x.at <= until);
      if (!t) break;
      w.now = t.at; t.done = true; t.fn();
    }
    w.now = until; await w.flush();
  };
  return w;
}
async function settled(p) { let v = 'pending'; p.then(x => { v = x; }); for (let i = 0; i < 20; i++) await Promise.resolve(); return v; }

const results = [];
function check(name, ok, detail) { results.push(ok); console.log((ok ? 'PASS ' : 'FAIL ') + name + (detail ? ' :: ' + detail : '')); }

(async () => {
  { // 1. everything downloads: one reload, answer true
    const w = world(); const p = w.call(['https://admin.example.test/main.dart.js_12.part.js'], false);
    await w.advance(100);
    check('all downloads succeed: one reload, answer true', w.reloads === 1 && (await settled(p)) === true, `reloads=${w.reloads} fetched=${w.fetched.length}`);
    check('every download bypasses the cache', w.fetched.every(f => f.cache === 'reload'));
    await w.advance(60000);
    check('the 30 s fallback does not reload a second time', w.reloads === 1);
  }
  { // 2. main.dart.js fails at once, the bootstrap hangs: no reload, answer false at once
    const w = world({ responses: { 'main.dart.js': 'fail', 'flutter_bootstrap.js': 'hang' } });
    const p = w.call([], true);
    await w.advance(10);
    check('main fails while another download hangs: answer false at once', (await settled(p)) === false);
    await w.advance(60000);
    check('...and the 30 s fallback never reloads', w.reloads === 0);
  }
  { // 3. main.dart.js slower than 30 s: reload at 30 s, answer true
    const w = world({ responses: { 'main.dart.js': 'slow' } });
    const p = w.call([], true);
    await w.advance(29000);
    check('slow main: nothing before 30 s', w.reloads === 0 && (await settled(p)) === 'pending');
    await w.advance(2000);
    check('slow main: one reload at 30 s, answer true', w.reloads === 1 && (await settled(p)) === true);
    await w.advance(20000);
    check('slow main: still one reload after it arrives', w.reloads === 1);
  }
  { // 4. offline
    const w = world({ responses: { 'main.dart.js': 'fail', 'flutter_bootstrap.js': 'fail' } });
    const p = w.call([], false);
    await w.advance(60000);
    check('offline: no reload, answer false', w.reloads === 0 && (await settled(p)) === false);
  }
  { // 5. a 404 for main.dart.js counts as a failure
    const w = world({ responses: { 'main.dart.js': '404' } });
    const p = w.call([], true);
    await w.advance(60000);
    check('main.dart.js 404: no reload, answer false', w.reloads === 0 && (await settled(p)) === false);
  }
  { // 6. two-minute limit for automatic calls; a press always runs
    const w = world();
    w.call([], false); await w.advance(100);
    const p2 = w.call([], false); await w.advance(100);
    check('second automatic call inside two minutes: refused, no download', (await settled(p2)) === false && w.reloads === 1 && w.fetched.length === 2);
    const p3 = w.call([], true); await w.advance(100);
    check('a press inside two minutes still runs', (await settled(p3)) === true && w.reloads === 2);
    w.now += 121000;
    const p4 = w.call([], false); await w.advance(100);
    check('an automatic call after two minutes runs again', (await settled(p4)) === true && w.reloads === 3);
  }
  { // 7. storage blocked: automatic refused without downloading, a press runs
    const w = world({ storage: 'throws' });
    const p = w.call([], false); await w.advance(100);
    check('storage blocked: automatic call refused, nothing downloaded', (await settled(p)) === false && w.fetched.length === 0 && w.reloads === 0);
    const p2 = w.call([], true); await w.advance(100);
    check('storage blocked: a press still runs', (await settled(p2)) === true && w.reloads === 1);
  }
  { // 8. storage readable but not writable (old private windows)
    const w = world({ storage: 'setThrows' });
    const p = w.call([], false); await w.advance(100);
    check('storage not writable: automatic call refused', (await settled(p)) === false && w.fetched.length === 0);
  }
  { // 9. only this site's files are downloaded, each once
    const w = world();
    w.call(['https://evil.example/x.js', '/main.dart.js', 'main.dart.js_3.part.js', 'main.dart.js_3.part.js'], true);
    await w.advance(100);
    const us = w.fetched.map(f => f.u);
    check('other sites never downloaded; no duplicates', !us.some(u => u.includes('evil')) && new Set(us).size === us.length && us.includes('https://admin.example.test/main.dart.js_3.part.js'), us.join(' '));
  }
  const bad = results.filter(x => !x).length;
  if (bad) { console.log(`FRESH RELOAD CHECK FAILED: ${bad} of ${results.length}`); process.exit(1); }
  console.log(`fresh reload: all ${results.length} cases behave (one reload, none offline, never a loop)`);
})();
