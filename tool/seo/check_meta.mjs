#!/usr/bin/env node
// Checks what a crawler actually receives, across every prerendered route.
//
// prerender.mjs writes 125 HTML files and nothing verified them. The
// first run of this check found thirteen titles Google would truncate,
// including the homepage, /umrah-packages, /hajj-packages and /visas —
// cut from the END, which on a package page is where the price is.
//
// It fails the build rather than warning, because these regress silently:
// a title grows by six characters in an ordinary copy edit and nothing
// anywhere says so.
//
// Run: node tool/seo/check_meta.mjs   (after prerender.mjs)
import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join, relative } from 'node:path';

const ROOT = join(new URL('../..', import.meta.url).pathname.replace(/\/$/, ''), 'build/web');
const ORIGIN = 'https://mavensflytravel.com';

// Google truncates a title around 580 CSS pixels. Character counts are a
// proxy for that and 60 is the widely used, slightly conservative line.
const MAX_TITLE = 60;
// prerender.mjs clamps descriptions at 158; anything longer means the
// clamp was bypassed.
const MAX_DESC = 158;

// ENTITIES ARE ONE CHARACTER TO A CRAWLER, NOT FIVE.
// Measuring raw markup counts "&amp;" as 5 and "&quot;" as 6, which
// inflated every title containing an ampersand. The first version of
// this check reported 28 problems; 13 of them were this bug.
const decode = (t) =>
  t.replace(/&amp;/g, '&').replace(/&quot;/g, '"').replace(/&#0?39;/g, "'")
   .replace(/&#x27;/g, "'").replace(/&lt;/g, '<').replace(/&gt;/g, '>')
   .replace(/&nbsp;/g, ' ').replace(/&mdash;/g, '—').replace(/&ndash;/g, '–');

function* pages(dir) {
  for (const e of readdirSync(dir)) {
    const p = join(dir, e);
    if (statSync(p).isDirectory()) yield* pages(p);
    else if (e === 'index.html') yield p;
  }
}
const pick = (s, re) => { const m = s.match(re); return m ? decode(m[1].trim()) : null; };

const fail = [];
const note = [];
const titles = new Map();
const descs = new Map();
// Inbound-link graph. A route in the sitemap that nothing links to is an
// orphan: Google finds it and treats it as a page nobody thinks matters.
// Twenty-two routes were orphans before the crawlable footer existed.
const allRoutes = new Set();
const noindexRoutes = new Set();
const inbound = new Map();
let n = 0;

for (const file of pages(ROOT)) {
  n++;
  const s = readFileSync(file, 'utf8');
  const route = '/' + relative(ROOT, file).replace(/index\.html$/, '').replace(/\/$/, '');
  const title = pick(s, /<title>([\s\S]*?)<\/title>/i);
  const desc = pick(s, /<meta name="description" content="([\s\S]*?)"/i);
  const canon = pick(s, /<link rel="canonical" href="([\s\S]*?)"/i);
  const h1 = pick(s, /<h1[^>]*>([\s\S]*?)<\/h1>/i);
  const lds = [...s.matchAll(/<script type="application\/ld\+json">([\s\S]*?)<\/script>/gi)].map((m) => m[1]);
  const noindex = /<meta name="robots" content="noindex">/i.test(s);

  allRoutes.add(route);
  if (noindex) noindexRoutes.add(route);
  for (const m of s.matchAll(/<a[^>]+href="([^"]+)"/gi)) {
    let h = m[1];
    if (h.startsWith(ORIGIN)) h = h.slice(ORIGIN.length) || '/';
    if (!h.startsWith('/')) continue;
    h = h.split('#')[0].split('?')[0].replace(/\/$/, '') || '/';
    if (h === route) continue;               // self-links prove nothing
    if (!inbound.has(h)) inbound.set(h, new Set());
    inbound.get(h).add(route);
  }

  if (!title) fail.push(`${route}  no <title>`);
  else {
    if (title.length > MAX_TITLE) fail.push(`${route}  title ${title.length} chars (max ${MAX_TITLE}): ${title}`);
    if (!titles.has(title)) titles.set(title, []);
    titles.get(title).push(route);
  }

  if (!desc) fail.push(`${route}  no meta description`);
  else {
    if (desc.length > MAX_DESC) fail.push(`${route}  description ${desc.length} chars (max ${MAX_DESC})`);
    // A short description is NOT a failure. Privacy and terms pages have
    // little to say and padding them to 155 characters would be worse
    // copy for a worse reason.
    if (desc.length < 70) note.push(`${route}  description only ${desc.length} chars`);
    if (!descs.has(desc)) descs.set(desc, []);
    descs.get(desc).push(route);
  }

  if (!canon) fail.push(`${route}  no canonical`);
  else {
    const want = (ORIGIN + (route === '/' ? '/' : route)).replace(/\/$/, '');
    if (canon.replace(/\/$/, '') !== want) fail.push(`${route}  canonical points at ${canon}`);
  }

  if (!h1) fail.push(`${route}  no <h1>`);
  if (!lds.length) fail.push(`${route}  no JSON-LD`);
  for (const ld of lds) {
    try { JSON.parse(ld); }
    catch (e) { fail.push(`${route}  JSON-LD does not parse: ${e.message.slice(0, 70)}`); }
  }
}

for (const r of allRoutes) {
  if (r === '/') continue;
  // A noindex page is an ad landing page: it is reached by the ad, not
  // the crawl, and internally linking to a page that asks not to be
  // indexed sends crawlers somewhere they are told to ignore. Exempt
  // from the orphan rule ONLY when the page itself says noindex — the
  // exemption cannot be claimed from the manifest by mistake.
  if (noindexRoutes.has(r)) continue;
  if (!inbound.get(r)?.size) fail.push(`${r}  ORPHAN — no page links to it`);
}
for (const [t, rs] of titles) {
  if (rs.length > 1) fail.push(`duplicate title on ${rs.length} routes ("${t.slice(0, 48)}…"): ${rs.slice(0, 5).join(', ')}`);
}
for (const [, rs] of descs) {
  if (rs.length > 1) fail.push(`duplicate description on ${rs.length} routes: ${rs.slice(0, 5).join(', ')}`);
}

if (note.length) {
  console.log(`meta check: ${note.length} short description(s), allowed:`);
  note.forEach((x) => console.log(`  ${x}`));
}
if (!fail.length) {
  console.log(`meta check: ${n} routes — titles, descriptions, canonicals, H1, JSON-LD and inbound links all sound`);
  process.exit(0);
}
console.error(`\nMETA CHECK FAILED — ${fail.length} problem(s) across ${n} routes:\n`);
fail.forEach((x) => console.error(`  ${x}`));
console.error('\nEdit tool/seo/routes.mjs. Titles are measured DECODED, so "&" counts as one.');
process.exit(1);
