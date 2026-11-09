#!/usr/bin/env node
// Every route the SEO manifest prerenders must exist in the Flutter
// router AT RUNTIME — not merely match a pattern in its source.
//
// The bug class this guards (2026-11-09): the router declares the city
// landing pages in a loop as '/umrah-packages/${city.slug}'.
// check_links.mjs treats that interpolation as a wildcard matching ANY
// segment, so it passed '/umrah-packages/family-umrah' — but at runtime
// the loop produces one literal route per city (12 real cities), no city
// is called 'family-umrah', and the app rendered NotFoundScreen. Six
// Tier-1 pages (family-umrah + the 5 duration pages) shipped that way
// with every check green; the cost page ('/umrah-cost-from-pakistan')
// had the mirror fault the other way — in the manifest, missing from
// the router entirely — and broke the Docker build at check_links
// (fixed in commit 5f3d207; the six pages in commit bb15ed74).
//
// This check expands the city loop into the real slugs from
// lib/data/content/city_data.dart — the same source the router reads —
// so a manifest path matches only if a runtime route literal (or a
// genuine :param wildcard) covers it. It reads source only, so it runs
// in CI right after checkout, before any build.
//
// Run: node tool/build/check_routes_parity.mjs
import { readFileSync } from 'node:fs';
import { join } from 'node:path';

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const ROUTER = join(ROOT, 'lib/core/routing/app_router.dart');
const CITIES = join(ROOT, 'lib/data/content/city_data.dart');
const MANIFEST = new URL('../seo/routes.mjs', import.meta.url);

function fail(message) {
  console.error(`check_routes_parity: ${message}`);
  process.exit(1);
}

function read(path, what) {
  try {
    return readFileSync(path, 'utf8');
  } catch {
    fail(`cannot read ${what} at ${path} — has it moved?`);
  }
}

// ── The routes the manifest prerenders ──────────────────────────────
// Dynamic import so a missing or broken manifest fails with the same
// readable message as the other reads, instead of a module stack trace.
let routes;
try {
  ({ routes } = await import(MANIFEST));
} catch {
  fail(`cannot import tool/seo/routes.mjs — has it moved?`);
}
const manifest = [...new Set(routes.map((r) => r.path).filter(Boolean))];
if (!manifest.length) {
  fail('no routes in tool/seo/routes.mjs — has it moved?');
}

// ── The real city slugs — the router's own source of truth ──────────
const citySrc = read(CITIES, 'city data');
const slugs = [...citySrc.matchAll(/slug:\s*['"]([^'"]+)['"]/g)].map((m) => m[1]);
if (!slugs.length) {
  fail('no city slugs in lib/data/content/city_data.dart — has it moved?');
}

// ── The routes the router declares ───────────────────────────────────
const routerSrc = read(ROUTER, 'router');
const declared = [...routerSrc.matchAll(/path:\s*'([^']+)'/g)].map((m) => m[1]);
if (!declared.length) {
  fail('no path: entries in lib/core/routing/app_router.dart — has it moved?');
}

// A declared path becomes runtime routes as follows:
//   - '/umrah-packages/${city.slug}' → one literal per real city slug.
//     This is the expansion check_links skips, and the whole point here:
//     a non-city slug must NOT match.
//   - A path with any OTHER interpolation is not a city loop, so it is
//     treated as a single-segment wildcard (the conservative reading).
//   - ':param' segments are genuine go_router wildcards: one segment.
//   - Everything else is a literal.
const literals = new Set();
const patterns = [];
for (const p of declared) {
  if (/\$\{[^}]*city[^}]*\}/.test(p)) {
    // One interpolation per path in this router; a second one would make
    // the expansion ambiguous, so fall through to the wildcard reading.
    const count = (p.match(/\$\{[^}]*city[^}]*\}/g) || []).length;
    if (count === 1) {
      for (const slug of slugs) {
        literals.add(p.replace(/\$\{[^}]*city[^}]*\}/, slug));
      }
      continue;
    }
  }
  if (p.includes('${') || p.includes(':')) {
    const re = p
      .replace(/\$\{[^}]+\}/g, '') // interpolation → sentinel
      .replace(/[.*+?^${}()|[\]\\]/g, '\\$&') // escape the rest
      .replace(/:[A-Za-z_]+/g, '[^/]+') // :param → wildcard
      .replace(//g, '[^/]+'); // sentinel → wildcard
    patterns.push(new RegExp(`^${re}$`));
  } else {
    literals.add(p);
  }
}

const norm = (p) => (p.length > 1 ? p.replace(/\/$/, '') : p);
const covered = (path) => {
  const p = norm(path);
  return literals.has(p) || patterns.some((re) => re.test(p));
};

// ── The check ───────────────────────────────────────────────────────
const uncovered = manifest.filter((p) => !covered(p)).sort();
console.log(
  `routes parity: ${manifest.length} manifest routes; ` +
    `${declared.length} declared router paths (${literals.size} runtime literals, ` +
    `${patterns.length} :param patterns, ${slugs.length} city slugs)`,
);
if (!uncovered.length) {
  console.log('all manifest routes resolve to a runtime route');
  process.exit(0);
}
console.error(
  `\nROUTES PARITY FAILED — ${uncovered.length} manifest route(s) match no runtime route:\n`,
);
uncovered.forEach((p) => console.error(`  ${p}`));
console.error(
  '\nEach one renders NotFoundScreen in the app even though check_links ' +
    'passes it. Add a GoRoute in lib/core/routing/app_router.dart.',
);
process.exit(1);
