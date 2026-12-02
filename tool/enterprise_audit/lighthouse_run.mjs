#!/usr/bin/env node
// Lab speed tests of the live MavensFLY public site with Lighthouse.
//
// Runs Lighthouse against production URLs and writes one JSON per run plus a
// summary. These are LAB numbers from a cloud container, not what a visitor in
// Pakistan experiences: read them to compare pages and to find causes, not as
// field data.
//
// Analytics hit endpoints are blocked so the test visits are not counted as
// real visitors. Tag Manager and gtag still load and run, so their cost is
// measured.
//
// Usage:
//   LH_DIR=<dir with node_modules/lighthouse> node tool/enterprise_audit/lighthouse_run.mjs <out_dir>
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';

const ORIGIN = 'https://mavensflytravel.com';
const outDir = process.argv[2];
const lhDir = process.env.LH_DIR;
const bin = path.join(lhDir, 'node_modules/.bin/lighthouse');
const rawDir = path.join(outDir, 'lighthouse-raw');
fs.mkdirSync(rawDir, { recursive: true });

// [route, mobile runs, desktop runs]
const PLAN = [
  ['/', 3, 1],
  ['/umrah-packages', 3, 1],
  ['/package/umrah-economy-15', 3, 1],
  ['/visas', 3, 1],
  ['/contact', 3, 1],
  ['/travel-agency-in-lahore', 3, 1],
  ['/book/umrah-economy-15', 1, 0],
  ['/hajj-packages', 1, 0],
  ['/tours', 1, 0],
  ['/guides/ihram-guide', 1, 0],
  ['/umrah-packages/15-days-umrah', 1, 0],
  ['/visas/saudi-arabia-umrah', 1, 0],
  ['/destinations/dubai', 1, 0],
  ['/plan', 1, 0],
  ['/track', 1, 0],
  ['/faqs', 1, 0],
];

const BLOCK = [
  '*google-analytics.com/g/collect*', '*analytics.google.com/g/collect*',
  '*google-analytics.com/collect*', '*doubleclick.net*', '*clarity.ms/collect*',
  '*facebook.com/tr*', '*firestore.googleapis.com*',
];

const proxy = process.env.HTTPS_PROXY || process.env.https_proxy || '';
const chromeFlags = ['--headless=new', '--no-sandbox', '--disable-dev-shm-usage']
  .concat(proxy ? [`--proxy-server=${proxy}`] : []).join(' ');

function run(route, formFactor, n) {
  const slug = (route === '/' ? 'home' : route.slice(1).replace(/\//g, '__')) + `-${formFactor}-${n}`;
  const out = path.join(rawDir, slug + '.json');
  const args = [ORIGIN + route, '--quiet', '--output=json', `--output-path=${out}`,
    '--only-categories=performance,accessibility,best-practices,seo',
    `--chrome-flags=${chromeFlags}`, '--max-wait-for-load=60000',
    ...BLOCK.map((b) => `--blocked-url-patterns=${b}`)];
  if (formFactor === 'desktop') args.push('--preset=desktop');
  try {
    execFileSync(bin, args, { stdio: ['ignore', 'ignore', 'pipe'], timeout: 180000,
      env: { ...process.env, CHROME_PATH: process.env.CHROME_PATH || '/opt/pw-browsers/chromium' } });
  } catch (e) {
    return { route, formFactor, n, error: String(e.stderr || e.message).slice(0, 300) };
  }
  const j = JSON.parse(fs.readFileSync(out, 'utf8'));
  const a = j.audits;
  const num = (id) => (a[id] && typeof a[id].numericValue === 'number' ? a[id].numericValue : null);
  const failing = (cat) => (j.categories[cat]?.auditRefs || [])
    .map((r) => a[r.id]).filter((x) => x && x.score !== null && x.score < 0.9 && x.scoreDisplayMode !== 'notApplicable' && x.scoreDisplayMode !== 'informative' && x.scoreDisplayMode !== 'manual')
    .map((x) => ({ id: x.id, title: x.title, score: x.score, display: x.displayValue || '' }));
  const lcpEl = a['largest-contentful-paint-element']?.details?.items?.[0]?.items?.[0]?.node;
  const opp = Object.values(a).filter((x) => x.details && x.details.type === 'opportunity' && (x.details.overallSavingsMs > 0 || x.details.overallSavingsBytes > 0))
    .map((x) => ({ id: x.id, title: x.title, ms: Math.round(x.details.overallSavingsMs || 0), bytes: Math.round(x.details.overallSavingsBytes || 0) }));
  const rs = a['resource-summary']?.details?.items || [];
  const third = (a['third-party-summary']?.details?.items || []).map((i) => ({
    entity: typeof i.entity === 'string' ? i.entity : i.entity?.text, bytes: i.transferSize, blocking_ms: Math.round(i.blockingTime || 0), main_ms: Math.round(i.mainThreadTime || 0) }));
  const res = {
    route, formFactor, n, file: path.relative(outDir, out),
    lighthouse: j.lighthouseVersion, fetchTime: j.fetchTime, userAgent: j.environment?.hostUserAgent,
    benchmarkIndex: j.environment?.benchmarkIndex, throttling: j.configSettings?.throttlingMethod,
    scores: Object.fromEntries(Object.entries(j.categories).map(([k, v]) => [k, v.score === null ? null : Math.round(v.score * 100)])),
    fcp_ms: num('first-contentful-paint'), lcp_ms: num('largest-contentful-paint'), tbt_ms: num('total-blocking-time'),
    cls: num('cumulative-layout-shift'), si_ms: num('speed-index'), tti_ms: num('interactive'),
    ttfb_ms: num('server-response-time'), total_bytes: num('total-byte-weight'), dom_size: num('dom-size'),
    requests: a['network-requests']?.details?.items?.length ?? null,
    lcp_element: lcpEl ? { selector: lcpEl.selector, snippet: (lcpEl.snippet || '').slice(0, 200) } : null,
    resource_summary: rs.map((i) => ({ type: i.resourceType, requests: i.requestCount, bytes: i.transferSize })),
    third_party: third, opportunities: opp,
    failing: { performance: failing('performance'), accessibility: failing('accessibility'), 'best-practices': failing('best-practices'), seo: failing('seo') },
    runWarnings: j.runWarnings || [],
  };
  return res;
}

const results = [];
for (const [route, m, d] of PLAN) {
  for (let i = 1; i <= m; i++) { const r = run(route, 'mobile', i); results.push(r); console.log(JSON.stringify({ route, ff: 'mobile', i, s: r.scores, lcp: r.lcp_ms, tbt: r.tbt_ms, cls: r.cls, err: r.error })); }
  for (let i = 1; i <= d; i++) { const r = run(route, 'desktop', i); results.push(r); console.log(JSON.stringify({ route, ff: 'desktop', i, s: r.scores, lcp: r.lcp_ms, tbt: r.tbt_ms, cls: r.cls, err: r.error })); }
  fs.writeFileSync(path.join(outDir, 'lighthouse.json'), JSON.stringify(results, null, 1));
}

// ---- summary (median of runs) -------------------------------------------
const med = (xs) => { const s = xs.filter((x) => x !== null && x !== undefined).sort((a, b) => a - b); return s.length ? s[Math.floor((s.length - 1) / 2)] : null; };
const groups = {};
for (const r of results) { if (r.error) continue; (groups[`${r.route}|${r.formFactor}`] ||= []).push(r); }
const L = ['# MavensFLY public website — Lighthouse lab results\n',
  `Lighthouse ${results.find((r) => r.lighthouse)?.lighthouse || ''}, run against the live site ${ORIGIN} from a cloud container through an HTTPS proxy.`,
  'Mobile runs use the Lighthouse mobile preset (simulated slow 4G, 4x CPU slowdown, 412 px wide). Desktop runs use the desktop preset.',
  'Where a page was run three times the table shows the median. **These are lab numbers, not field data**: real visitors in Pakistan on real phones will differ. Field data (Chrome UX Report) could not be retrieved.',
  'Analytics hit endpoints were blocked so test visits are not counted as visitors; Tag Manager itself still loaded.\n',
  '| Page | Device | Runs | Perf | A11y | Best pr. | SEO | FCP s | LCP s | TBT ms | CLS | Speed idx s | Weight KB | Requests |',
  '|---|---|---|---|---|---|---|---|---|---|---|---|---|---|'];
for (const [k, rs] of Object.entries(groups)) {
  const [route, ff] = k.split('|');
  const m = (f) => med(rs.map(f));
  const s = (v, d = 1) => (v === null ? '' : (v / 1000).toFixed(d));
  L.push(`| \`${route}\` | ${ff} | ${rs.length} | ${m((r) => r.scores.performance)} | ${m((r) => r.scores.accessibility)} | ${m((r) => r.scores['best-practices'])} | ${m((r) => r.scores.seo)} | ${s(m((r) => r.fcp_ms))} | ${s(m((r) => r.lcp_ms))} | ${Math.round(m((r) => r.tbt_ms) ?? 0)} | ${(m((r) => r.cls) ?? 0).toFixed(3)} | ${s(m((r) => r.si_ms))} | ${Math.round((m((r) => r.total_bytes) ?? 0) / 1024)} | ${m((r) => r.requests)} |`);
}
L.push('', '## Largest element painted (LCP element) per page\n');
for (const [k, rs] of Object.entries(groups)) { const r = rs[0]; if (r.lcp_element) L.push(`- \`${k.replace('|', '` ')} — \`${r.lcp_element.selector}\` — ${r.lcp_element.snippet.replace(/\|/g, '\\|')}`); }
L.push('', '## Checks that did not pass (first run of each page)\n');
for (const [k, rs] of Object.entries(groups)) {
  const r = rs[0];
  const all = [].concat(...Object.entries(r.failing).map(([c, xs]) => xs.map((x) => `${c}: ${x.title}${x.display ? ' (' + x.display + ')' : ''}`)));
  L.push(`### \`${k.replace('|', '` — ')}\n`);
  for (const x of all) L.push(`- ${x}`);
  if (r.opportunities.length) L.push('', 'Estimated savings: ' + r.opportunities.map((o) => `${o.title} (${o.ms} ms, ${Math.round(o.bytes / 1024)} KB)`).join('; '));
  if (r.third_party.length) L.push('', 'Third parties: ' + r.third_party.map((t) => `${t.entity} ${Math.round((t.bytes || 0) / 1024)} KB, main thread ${t.main_ms} ms`).join('; '));
  L.push('');
}
const errs = results.filter((r) => r.error);
if (errs.length) { L.push('## Runs that failed\n'); for (const e of errs) L.push(`- \`${e.route}\` ${e.formFactor} #${e.n}: ${e.error}`); }
fs.writeFileSync(path.join(outDir, 'LIGHTHOUSE.md'), L.join('\n') + '\n');
console.log('done', results.length, 'runs,', errs.length, 'errors');
