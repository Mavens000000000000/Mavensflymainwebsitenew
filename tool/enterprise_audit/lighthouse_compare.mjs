#!/usr/bin/env node
// Lab speed comparison of two locally served copies of the site (before and
// after a change), with Lighthouse mobile settings (simulated slow 4G, 4x CPU).
//
// Runs alternate between the two copies so that background load on the test
// machine affects both equally. Local copies have no CDN and no real network
// distance, so read the DIFFERENCE between the two columns, not the absolute
// values; the live-site numbers are in evidence/LIGHTHOUSE.md.
//
// Usage:
//   LH_DIR=<dir with node_modules/lighthouse> node tool/enterprise_audit/lighthouse_compare.mjs \
//     <before_url> <after_url> <out_dir> [runs] [route ...]
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';

const [before, after, outDir] = process.argv.slice(2, 5);
const runs = parseInt(process.argv[5] || '3', 10);
const routes = process.argv.slice(6).length ? process.argv.slice(6) : ['/', '/umrah-packages', '/package/umrah-economy-15', '/visas'];
const bin = path.join(process.env.LH_DIR, 'node_modules/.bin/lighthouse');
fs.mkdirSync(outDir, { recursive: true });
const proxy = process.env.HTTPS_PROXY || '';
const chromeFlags = ['--headless=new', '--no-sandbox', '--disable-dev-shm-usage'].concat(proxy ? [`--proxy-server=${proxy}`, '--proxy-bypass-list=<-loopback>;127.0.0.1;localhost'] : []).join(' ');
// note: "--proxy-bypass-list=<-loopback>" would SEND loopback through the proxy; we want the opposite, so list the hosts only
const flags = chromeFlags.replace('<-loopback>;', '');
const BLOCK = ['*googletagmanager.com*', '*google-analytics.com*', '*analytics.google.com*', '*doubleclick.net*', '*firestore.googleapis.com*'];

function run(base, route, tag, i) {
  const out = path.join(outDir, `${tag}-${route === '/' ? 'home' : route.slice(1).replace(/\//g, '__')}-${i}.json`);
  try {
    execFileSync(bin, [base + route, '--quiet', '--output=json', `--output-path=${out}`, '--only-categories=performance',
      `--chrome-flags=${flags}`, ...BLOCK.map((b) => `--blocked-url-patterns=${b}`)],
    { stdio: ['ignore', 'ignore', 'pipe'], timeout: 180000, env: { ...process.env, CHROME_PATH: '/opt/pw-browsers/chromium' } });
    const j = JSON.parse(fs.readFileSync(out, 'utf8'));
    const a = j.audits;
    fs.unlinkSync(out);
    return { score: Math.round(j.categories.performance.score * 100), fcp: a['first-contentful-paint'].numericValue, lcp: a['largest-contentful-paint'].numericValue,
      tbt: a['total-blocking-time'].numericValue, cls: a['cumulative-layout-shift'].numericValue, si: a['speed-index'].numericValue,
      bytes: a['total-byte-weight'].numericValue, requests: a['network-requests'].details.items.length,
      origins: new Set(a['network-requests'].details.items.map((r) => { try { return new URL(r.url).host; } catch (e) { return ''; } })).size,
      blocking: (a['render-blocking-resources']?.details?.items || []).map((r) => r.url.replace(base, '')) };
  } catch (e) { return { error: String(e.stderr || e.message).slice(0, 200) }; }
}
const med = (xs) => { const s = xs.filter((x) => typeof x === 'number').sort((a, b) => a - b); return s.length ? s[Math.floor((s.length - 1) / 2)] : null; };
const res = {};
for (const route of routes) {
  res[route] = { before: [], after: [] };
  for (let i = 1; i <= runs; i++) {
    res[route].before.push(run(before, route, 'before', i));
    res[route].after.push(run(after, route, 'after', i));
    console.log(route, i, JSON.stringify({ b: res[route].before.at(-1).lcp, a: res[route].after.at(-1).lcp }));
  }
  fs.writeFileSync(path.join(outDir, 'compare.json'), JSON.stringify(res, null, 1));
}
const L = ['# Lab speed comparison: current site against the fix branch\n',
  `Lighthouse mobile settings (simulated slow 4G, 4x CPU slowdown), ${runs} runs per page per copy, median shown. Both copies were served by the same local nginx on the test machine, runs alternated between them.`,
  'Local copies have no CDN and no network distance: **read the difference between the two columns, not the absolute values.** Analytics was blocked on both. These are lab numbers, not field data.\n',
  '| Page | Copy | Score | First paint s | Largest paint s | Blocking ms | Layout shift | Speed index s | Requests | Origins contacted | Render-blocking files |',
  '|---|---|---|---|---|---|---|---|---|---|---|'];
for (const [route, r] of Object.entries(res)) {
  for (const k of ['before', 'after']) {
    const m = (f) => med(r[k].map(f));
    const s = (v) => (v === null ? '' : (v / 1000).toFixed(2));
    const first = r[k].find((x) => !x.error) || {};
    L.push(`| \`${route}\` | ${k} | ${m((x) => x.score)} | ${s(m((x) => x.fcp))} | ${s(m((x) => x.lcp))} | ${Math.round(m((x) => x.tbt) ?? 0)} | ${(m((x) => x.cls) ?? 0).toFixed(3)} | ${s(m((x) => x.si))} | ${m((x) => x.requests)} | ${m((x) => x.origins)} | ${(first.blocking || []).length}: ${(first.blocking || []).map((b) => b.replace(/^https?:\/\//, '').slice(0, 44)).join(', ')} |`);
  }
}
fs.writeFileSync(path.join(outDir, 'COMPARE.md'), L.join('\n') + '\n');
console.log('done');
