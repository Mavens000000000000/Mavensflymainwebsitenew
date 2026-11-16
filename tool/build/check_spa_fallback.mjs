#!/usr/bin/env node
// P0-01 gate: the nginx SPA-fallback maps must agree with the router,
// the SEO manifest, and the Dart data — or a bogus slug gets the
// homepage shell again (or a real route 404s).
//
// The bug class this guards (2026-11-16): docker/nginx.conf's
// $mf_spa_fallback map was PREFIX-granular — one alternation listing
// every route family, plus `~^/(package|book|promo|apply-visa|info)/`
// and `~^/travel-agency-in-`. Any slug under a real prefix fell
// through to /index.html with HTTP 200, so /guides/nonexistent-slug,
// /package/no-such-package and nine other bogus probes all returned
// byte-identical homepage HTML (md5 83458699…). The map is now EXACT
// where the valid set is known; a prefix survives only where the valid
// set can grow BETWEEN deploys (Firestore/CMS content). This script
// pins that shape in CI, so a future edit cannot quietly reopen a
// whole family of duplicates — and cannot 404 a real route either.
//
// What it checks (all static, no nginx needed — runs in CI):
//   1. $mf_spa_fallback has no prefix regex outside the 7 justified
//      runtime-open prefixes below. A `(a|b|c)(/.*)?$` alternation,
//      or any other family prefix, fails.
//   2. Every regex in the map is single-segment anchored (`[^/]+$`):
//      /package/foo/bar is no route and must 404.
//   3. Every exact map entry is a real router path AND is not a
//      manifest route (prerendered routes are served by try_files;
//      a map entry for one is dead weight that hides drift).
//   4. Every non-manifest router path is covered: exact map entry,
//      justified prefix, or an nginx 301 location.
//   5. The 4 Dart-only visa slugs (Dart data minus manifest) are
//      exact map entries. (The 5 prerender-only Schengen slugs are
//      the reverse gap P1-09, not this check's business.)
//   6. For the static families (guides, destinations, info, cities)
//      every Dart slug is a manifest route — otherwise a real in-app
//      page has no prerender and no map entry, and would 404. The
//      fix for a missing one is a routes.mjs entry, never a map entry.
//   7. $mf_robots_tag tags only the declared transactional set.
//   8. /saudi-airline-promo-2026 is a 301, not a fallback entry.
//   9. firebase.json: no static-family glob rewrites; the 7
//      runtime-open globs present; legacy paths are redirects.
//
// Run: node tool/build/check_spa_fallback.mjs [--root <repo root>]
// Mirrors tool/build/check_routes_parity.mjs (same sources, same
// city-loop expansion); the two scripts are siblings, not substitutes:
// parity checks manifest → router, this one checks router → nginx map.
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';

const argv = process.argv.slice(2);
const rootFlag = argv.indexOf('--root');
const ROOT = (rootFlag >= 0 && argv[rootFlag + 1]
  ? argv[rootFlag + 1]
  : new URL('../..', import.meta.url).pathname
).replace(/\/$/, '');

const NGINX = join(ROOT, 'docker/nginx.conf');
const FIREBASE = join(ROOT, 'firebase.json');
const MANIFEST = join(ROOT, 'tool/seo/routes.mjs');
const ROUTER = join(ROOT, 'lib/core/routing/app_router.dart');
const CITIES = join(ROOT, 'lib/data/content/city_data.dart');
const VISAS = join(ROOT, 'lib/data/content/visa_countries_data.dart');
const GUIDES = join(ROOT, 'lib/data/content/guides_data.dart');
const DESTINATIONS = join(ROOT, 'lib/data/content/destinations_data.dart');
const INFO = join(ROOT, 'lib/data/content/info_pages_data.dart');

const failures = [];
const notes = [];
const fail = (m) => failures.push(m);

function read(path, what) {
  try {
    return readFileSync(path, 'utf8');
  } catch {
    fail(`cannot read ${what} at ${path} — has it moved?`);
    return '';
  }
}

// ── The 7 justified runtime-open prefixes ──────────────────────────
// Each one's valid set lives in Firestore/CMS and a new slug must
// render BETWEEN deploys (no prerender yet). Anything else as a
// prefix is a duplicate class waiting to happen. If a new family
// becomes runtime-open, add it here WITH its reason — the check fails
// closed until then.
const JUSTIFIED_PREFIXES = new Map([
  ['package', 'Firestore packages collection — desk adds packages between deploys'],
  ['book', 'same package ids as /package/ (booking flow)'],
  ['visas', 'Firestore visas collection — console "New Visa" takes any slug'],
  ['apply-visa', 'same live visa list as /visas/'],
  ['services', 'Firestore service categories — updated daily'],
  ['news', 'Firestore posts + legacy /news/{firestore-id} URLs'],
  ['promo', 'Firestore marketingPages + _index — ad clicks cannot wait for a deploy'],
]);

// ── The declared transactional noindex set ──────────────────────────
// Routes that are NEVER prerendered as indexable content. The shell
// carries the homepage canonical, so without this tag a crawler that
// does not run JavaScript sees an indexable homepage duplicate.
// /admin is deliberately NOT here: robots.txt Disallow already blocks
// crawling, so the tag would never be seen.
const ROBOTS_EXACT = new Set(['/services', '/account']);
const ROBOTS_PREFIXES = new Set(['apply-visa', 'book']);

// ── Sources ────────────────────────────────────────────────────────
const nginxSrc = read(NGINX, 'nginx.conf');
let routes;
try {
  ({ routes } = await import(pathToFileURL(MANIFEST).href));
} catch {
  fail('cannot import tool/seo/routes.mjs — has it moved?');
  routes = [];
}
const manifest = new Set(routes.map((r) => r.path).filter(Boolean));
const routerSrc = read(ROUTER, 'router');
const citySrc = read(CITIES, 'city data');
const citySlugs = [...citySrc.matchAll(/slug:\s*['"]([^'"]+)['"]/g)].map((m) => m[1]);

const slugsIn = (src, what) => {
  const s = [...src.matchAll(/slug:\s*['"]([^'"]+)['"]/g)].map((m) => m[1]);
  if (!s.length) fail(`no slugs in ${what} — has it moved?`);
  return s;
};
const visaSlugs = slugsIn(read(VISAS, 'visa data'), 'visa_countries_data.dart');
const guideSlugs = slugsIn(read(GUIDES, 'guide data'), 'guides_data.dart');
const destSlugs = slugsIn(read(DESTINATIONS, 'destination data'), 'destinations_data.dart');
const infoSlugs = slugsIn(read(INFO, 'info data'), 'info_pages_data.dart');

// ── Parse the two nginx maps ───────────────────────────────────────
function parseMap(src, name) {
  const m = src.match(new RegExp(`map \\$uri \\$${name} \\{([\\s\\S]*?)\\n\\}`, 'm'));
  if (!m) {
    fail(`no map $${name} in docker/nginx.conf — has it moved?`);
    return { exact: new Map(), regex: [] };
  }
  const exact = new Map();
  const regex = [];
  for (const line of m[1].split('\n')) {
    const t = line.trim();
    if (!t || t.startsWith('#') || t.startsWith('default')) continue;
    const mm = t.match(/^(~?\S+)\s+("[^"]*"|\S+)\s*;/);
    if (!mm) {
      fail(`unparsable $${name} map line: ${t}`);
      continue;
    }
    if (mm[1].startsWith('~')) regex.push({ pattern: mm[1], value: mm[2] });
    else exact.set(mm[1], mm[2]);
  }
  return { exact, regex };
}

const fallback = parseMap(nginxSrc, 'mf_spa_fallback');
const robots = parseMap(nginxSrc, 'mf_robots_tag');

// ── 1+2. Prefix discipline ─────────────────────────────────────────
const foundPrefixes = new Set();
for (const { pattern } of fallback.regex) {
  // Accepted shape only: ~^/(a|b|c)/[^/]+$
  const m = pattern.match(/^~\^\/\(([^)]+)\)\/\[\^\/\]\+\$$/);
  if (!m) {
    fail(`$mf_spa_fallback regex is not the single-segment justified form: ${pattern}`);
    continue;
  }
  for (const p of m[1].split('|')) {
    if (!JUSTIFIED_PREFIXES.has(p)) {
      fail(`$mf_spa_fallback prefix /${p}/ is not a justified runtime-open prefix — remove it or justify it in JUSTIFIED_PREFIXES`);
    }
    foundPrefixes.add(p);
  }
}
for (const p of JUSTIFIED_PREFIXES.keys()) {
  if (!foundPrefixes.has(p)) {
    fail(`$mf_spa_fallback is missing the justified prefix /${p}/ — ${JUSTIFIED_PREFIXES.get(p)}`);
  }
}

// ── Router paths (same expansion as check_routes_parity.mjs) ───────
const declared = [...routerSrc.matchAll(/path:\s*'([^']+)'/g)].map((m) => m[1]);
const literals = new Set();
const patterns = [];
for (const p of declared) {
  if (/\$\{[^}]*city[^}]*\}/.test(p)) {
    const count = (p.match(/\$\{[^}]*city[^}]*\}/g) || []).length;
    if (count === 1) {
      for (const slug of citySlugs) {
        literals.add(p.replace(/\$\{[^}]*city[^}]*\}/, slug));
      }
      continue;
    }
  }
  if (p.includes('${') || p.includes(':')) patterns.push(p);
  else literals.add(p);
}

// ── nginx 301 locations ────────────────────────────────────────────
const redirects301 = new Map(
  [...nginxSrc.matchAll(/location = (\/[^\s{]+)\s*\{\s*return 301\s+(\S+)\s*;?\s*\}/g)]
    .map((m) => [m[1], m[2]]),
);

// ── 3. Exact entries: real router paths, never manifest routes ─────
// An exact entry is valid if it is a literal router path OR matches
// one of the router's :param patterns (e.g. /visas/oman matches
// /visas/:slug — the 4 Dart-only visa slugs are exactly this case).
const patternRes = patterns.map((p) => {
  if (p.includes('${')) {
    fail(`router path ${p} has a non-city interpolation this check cannot expand — teach it the expansion before it can gate the map`);
    return /$^/;
  }
  return new RegExp(`^${p
    .replace(/[.*+?^${}()|[\]\\]/g, '\\$&')
    .replace(/:[A-Za-z_]+/g, '[^/]+')}$`);
});
const coveredByRouter = (path) =>
  literals.has(path) || patternRes.some((re) => re.test(path));
for (const path of fallback.exact.keys()) {
  if (fallback.exact.get(path) !== '1') {
    fail(`$mf_spa_fallback exact entry ${path} has value ${fallback.exact.get(path)} — expected 1`);
  }
  if (manifest.has(path)) {
    fail(`$mf_spa_fallback exact entry ${path} is a manifest route — try_files serves it first, so the entry is dead weight; remove it`);
  }
  if (!coveredByRouter(path)) {
    fail(`$mf_spa_fallback exact entry ${path} matches no router path — typo or stale route?`);
  }
}

// ── 4. Coverage: every non-manifest router path ────────────────────
const prefixCovers = (path) => {
  const seg = path.split('/').filter(Boolean)[0];
  return foundPrefixes.has(seg);
};
const uncovered = [];
for (const p of literals) {
  if (manifest.has(p)) continue;
  if (fallback.exact.has(p)) continue;
  if (redirects301.has(p)) continue;
  uncovered.push(p);
}
if (uncovered.length) {
  fail(`router paths with no manifest route, no map entry and no 301: ${uncovered.sort().join(', ')} — add a map entry (if Dart-only), a routes.mjs entry (if prerenderable), or a 301`);
}
for (const p of patterns) {
  const seg = p.split('/').filter(Boolean)[0];
  const param = p.split('/').filter(Boolean)[1] ?? '';
  if (param.startsWith(':')) {
    if (JUSTIFIED_PREFIXES.has(seg)) {
      // A runtime-open pattern with no justified prefix entry is a
      // real gap, not a note: a new Firestore slug would 404.
      if (!foundPrefixes.has(seg)) {
        fail(`${p}: no justified /${seg}/ prefix in $mf_spa_fallback — ${JUSTIFIED_PREFIXES.get(seg)}`);
      }
    } else {
      // A static-family pattern (guides, destinations, info) is
      // covered only if every valid slug is a manifest route —
      // asserted by check 6. Anything else must be named here.
      notes.push(`${p}: no prefix entry — relies on manifest coverage (check 6)`);
    }
  }
}

// ── 5. The 4 Dart-only visa slugs ──────────────────────────────────
const manifestVisas = new Set(
  [...manifest].filter((p) => p.startsWith('/visas/')).map((p) => p.split('/')[2]),
);
const dartOnlyVisas = visaSlugs.filter((s) => !manifestVisas.has(s));
for (const s of dartOnlyVisas) {
  if (!fallback.exact.has(`/visas/${s}`)) {
    fail(`Dart-only visa route /visas/${s} has no exact $mf_spa_fallback entry — it is a real page with no prerender; without the entry it 404s`);
  }
}
notes.push(`Dart-only visa routes in the map: ${dartOnlyVisas.map((s) => `/visas/${s}`).join(', ') || '(none)'}`);

// ── 6. Static families: every Dart slug must be a manifest route ───
const familyChecks = [
  ['guides', guideSlugs, (s) => `/guides/${s}`],
  ['destinations', destSlugs, (s) => `/destinations/${s}`],
  ['info', infoSlugs, (s) => `/info/${s}`],
  ['cities (umrah-packages)', citySlugs, (s) => `/umrah-packages/${s}`],
  ['cities (agency)', citySlugs, (s) => `/travel-agency-in-${s}`],
];
for (const [name, slugs, toPath] of familyChecks) {
  const missing = slugs.filter((s) => !manifest.has(toPath(s)));
  if (missing.length) {
    fail(`${name}: Dart slug(s) with no manifest route: ${missing.join(', ')} — add routes.mjs entries (prerender), never map entries; until then nginx 404s a real page`);
  }
}

// ── 7. Robots-tag discipline ───────────────────────────────────────
for (const [path, value] of robots.exact) {
  if (!ROBOTS_EXACT.has(path)) {
    fail(`$mf_robots_tag exact entry ${path} is not in the declared transactional set — tagging a real indexable page noindexes it`);
  }
  if (value !== '"noindex, nofollow"') {
    fail(`$mf_robots_tag ${path} has value ${value} — expected "noindex, nofollow"`);
  }
}
for (const p of ROBOTS_EXACT) {
  if (!robots.exact.has(p)) fail(`$mf_robots_tag is missing exact entry ${p}`);
}
const robotPrefixes = new Set();
for (const { pattern, value } of robots.regex) {
  const m = pattern.match(/^~\^\/([a-z-]+)\/\[\^\/\]\+\$$/);
  if (!m || !ROBOTS_PREFIXES.has(m[1])) {
    fail(`$mf_robots_tag regex ${pattern} is not a declared transactional prefix`);
    continue;
  }
  if (value !== '"noindex, nofollow"') {
    fail(`$mf_robots_tag ${pattern} has value ${value} — expected "noindex, nofollow"`);
  }
  robotPrefixes.add(m[1]);
}
for (const p of ROBOTS_PREFIXES) {
  if (!robotPrefixes.has(p)) fail(`$mf_robots_tag is missing the /${p}/ prefix entry`);
}

// ── 8. /saudi-airline-promo-2026 is a 301 ──────────────────────────
if (fallback.exact.has('/saudi-airline-promo-2026') || prefixCovers('/saudi-airline-promo-2026')) {
  fail('/saudi-airline-promo-2026 is still in $mf_spa_fallback — it must be a server 301 to /promo/saudi-promo-tickets, not a shell');
}
if (!redirects301.has('/saudi-airline-promo-2026')) {
  fail('no nginx 301 for /saudi-airline-promo-2026 — expected: return 301 …/promo/saudi-promo-tickets$is_args$args');
} else if (!redirects301.get('/saudi-airline-promo-2026').includes('/promo/saudi-promo-tickets')) {
  fail(`/saudi-airline-promo-2026 301s to ${redirects301.get('/saudi-airline-promo-2026')} — expected /promo/saudi-promo-tickets`);
}

// ── 9. firebase.json ───────────────────────────────────────────────
let firebase;
try {
  firebase = JSON.parse(read(FIREBASE, 'firebase.json'));
} catch {
  fail('firebase.json is not valid JSON');
}
if (firebase?.hosting) {
  const staticGlobs = ['/guides/**', '/destinations/**', '/info/**', '/umrah-packages/**', '/travel-agency-in-*'];
  for (const r of firebase.hosting.rewrites ?? []) {
    if (staticGlobs.includes(r.source)) {
      fail(`firebase.json rewrite ${r.source} is a static family glob — bogus slugs under it return 200 homepage HTML on the Firebase surface; remove it (prerendered files win first without a rewrite)`);
    }
    if (r.source === '/track') {
      fail('firebase.json rewrite /track is dead — /track is a prerendered (noindex) route whose static file wins first; remove the rewrite');
    }
    if (['/umrah', '/mavensfly', '/baku-tour-azerbaijan-travel', '/4-countries-tour', '/visa-assistancewith-mavensfly', '/about-mavensfly', '/saudi-airline-promo-2026'].includes(r.source)) {
      fail(`firebase.json rewrite ${r.source} should be a 301 redirect, not a shell rewrite`);
    }
  }
  const rewriteSources = new Set((firebase.hosting.rewrites ?? []).map((r) => r.source));
  for (const p of JUSTIFIED_PREFIXES.keys()) {
    if (!rewriteSources.has(`/${p}/**`) && !rewriteSources.has(`/${p}`)) {
      fail(`firebase.json is missing the /${p}/ rewrite for the runtime-open family`);
    }
  }
  const redirectSources = new Set((firebase.hosting.redirects ?? []).map((r) => r.source));
  for (const s of ['/umrah', '/mavensfly', '/baku-tour-azerbaijan-travel', '/4-countries-tour', '/visa-assistancewith-mavensfly', '/about-mavensfly', '/mavensfly-umrah-packages', '/28-days-umrah-packages', '/saudi-airline-promo-2026']) {
    if (!redirectSources.has(s)) fail(`firebase.json is missing the 301 redirect for ${s}`);
  }
  for (const h of firebase.hosting.headers ?? []) {
    for (const hh of h.headers ?? []) {
      if (hh.key === 'X-Robots-Tag' && !['/apply-visa/**', '/account', '/services', '/book/**'].includes(h.source)) {
        fail(`firebase.json X-Robots-Tag on ${h.source} is outside the declared transactional set`);
      }
    }
  }
}

// ── Verdict ────────────────────────────────────────────────────────
console.log(
  `spa fallback: ${manifest.size} manifest routes; ` +
  `${fallback.exact.size} exact map entries; ` +
  `${foundPrefixes.size} justified prefixes (${[...foundPrefixes].sort().join(', ')}); ` +
  `${redirects301.size} nginx 301s; ` +
  `${dartOnlyVisas.length} Dart-only visa routes`,
);
for (const n of notes) console.log(`  note: ${n}`);
if (!failures.length) {
  console.log('spa fallback: every real route reaches the app, every bogus slug 404s');
  process.exit(0);
}
console.error(`\nSPA FALLBACK CHECK FAILED — ${failures.length} problem(s):\n`);
failures.forEach((f) => console.error(`  ${f}`));
process.exit(1);
