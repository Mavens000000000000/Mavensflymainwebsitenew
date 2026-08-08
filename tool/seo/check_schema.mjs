#!/usr/bin/env node
// Structured-data rules that protect the business, not just the syntax.
//
// check_meta.mjs already proves every JSON-LD block PARSES. Parsing is
// not the risk. The risks are two decisions that have been carried in
// prose and code comments all along, either of which a well-meaning
// future edit would undo:
//
//   1. No self-serving review markup on this company's own Organization.
//      aggregateRating or review on your own business node is against
//      Google's structured-data policy and is a manual-action risk.
//      Adding "our 4.9 rating" to the schema is an obvious-looking
//      improvement and a costly one.
//
//   2. The Lahore office address appears ONLY on Lahore pages. The
//      /travel-agency-in-<city> pages carry a city-scoped node with
//      areaServed and parentOrganization and deliberately NO address,
//      because there is no office in Multan and claiming one is a false
//      local signal.
//
// An audit of all 125 routes found both rules currently honoured and no
// missing required properties. This exists so they stay that way.
//
// Run: node tool/seo/check_schema.mjs   (after prerender.mjs)
import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join, relative } from 'node:path';

const ROOT = join(new URL('../..', import.meta.url).pathname.replace(/\/$/, ''), 'build/web');
const OFFICE_CITY = 'Lahore';

function* pages(dir) {
  for (const e of readdirSync(dir)) {
    const p = join(dir, e);
    if (statSync(p).isDirectory()) yield* pages(p);
    else if (e === 'index.html') yield p;
  }
}

const fail = [];
const note = new Map();
let routes = 0;

const isBiz = (t) => t === 'Organization' || t === 'TravelAgency' || t === 'LocalBusiness';

function walk(node, route, parentProp) {
  if (Array.isArray(node)) return node.forEach((v) => walk(v, route, parentProp));
  if (!node || typeof node !== 'object') return;
  const types = [].concat(node['@type'] || []);

  for (const t of types) {
    // ── Policy ────────────────────────────────────────────────────────
    if (isBiz(t) && (node.aggregateRating || node.review)) {
      fail.push(`${route}  ${t} carries ${node.aggregateRating ? 'aggregateRating' : 'review'} — ` +
                `self-serving review markup on your own business violates Google policy`);
    }
    // A city-scoped business node must not carry a postal address for a
    // different city. The @id is what marks it as city-scoped.
    if (isBiz(t) && typeof node['@id'] === 'string' && /travel-agency-in-([a-z-]+)/.test(node['@id'])) {
      const city = node['@id'].match(/travel-agency-in-([a-z-]+)/)[1];
      const locality = node.address?.addressLocality;
      if (locality && locality.toLowerCase() !== city.replace(/-/g, ' ')) {
        fail.push(`${route}  city node for "${city}" claims an address in ${locality} — ` +
                  `there is no office there. Only ${OFFICE_CITY} pages carry the office address.`);
      }
    }

    // ── Required properties Google actually enforces ──────────────────
    const need = (props) => props.forEach((p) => {
      if (!(p in node)) fail.push(`${route}  ${t} missing required "${p}"`);
    });
    if (t === 'Product') need(['name', 'offers']);
    // Only an Offer under `offers` is the kind that can show a price.
    // An Offer under `makesOffer` is a service-catalogue entry and needs
    // no price — requiring one there produced 750 false findings on the
    // first pass of this audit.
    if (t === 'Offer' && parentProp === 'offers') need(['price', 'priceCurrency']);
    if (t === 'FAQPage') need(['mainEntity']);
    if (t === 'Question') need(['name', 'acceptedAnswer']);
    if (t === 'Answer') need(['text']);
    if (t === 'BreadcrumbList') need(['itemListElement']);
    if (t === 'ListItem') need(['position']);
    if (t === 'Article') need(['headline']);
    if (t === 'WebSite') need(['name', 'url']);
    if (t === 'TravelAgency') need(['name', 'url']);

    // ── Reported, not enforced ────────────────────────────────────────
    // Article and Product images need photography this company does not
    // have. Pointing them at stock images of mosques it has no
    // relationship with would be a formal claim to a search engine that
    // the picture represents the product, which it does not.
    if ((t === 'Article' || t === 'Product') && !node.image) {
      const k = `${t}.image`;
      if (!note.has(k)) note.set(k, new Set());
      note.get(k).add(route);
    }
  }
  for (const [k, v] of Object.entries(node)) walk(v, route, k);
}

for (const file of pages(ROOT)) {
  routes++;
  const s = readFileSync(file, 'utf8');
  const route = '/' + relative(ROOT, file).replace(/index\.html$/, '').replace(/\/$/, '');
  for (const m of s.matchAll(/<script type="application\/ld\+json">([\s\S]*?)<\/script>/gi)) {
    let parsed;
    try { parsed = JSON.parse(m[1]); }
    catch { fail.push(`${route}  JSON-LD does not parse`); continue; }
    walk(parsed, route, null);
  }
}

for (const [k, rs] of note) {
  console.log(`schema note: ${k} absent on ${rs.size} route(s) — needs real photography, see docs/OWNER-TODO.md`);
}
if (!fail.length) {
  console.log(`schema check: ${routes} routes — no policy violations, no missing required properties`);
  process.exit(0);
}
console.error(`\nSCHEMA CHECK FAILED — ${fail.length}:\n`);
[...new Set(fail)].forEach((f) => console.error(`  ${f}`));
process.exit(1);
