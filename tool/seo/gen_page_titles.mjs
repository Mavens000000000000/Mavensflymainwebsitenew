#!/usr/bin/env node
// ─────────────────────────────────────────────────────────────────────────
// Generates lib/core/seo/page_titles.dart from the SEO route manifest.
//
// WHY THIS EXISTS
// ---------------
// tool/seo/prerender.mjs stamps a unique <title> into every route's HTML,
// which is what crawlers and social unfurlers read on first fetch. But the
// Flutter app then boots and MaterialApp's `title:` overwrites document.title
// with the brand name on EVERY route — so all 94 distinct titles collapsed
// into one for anything that executes JavaScript (Googlebot does), and every
// browser tab, bookmark and history entry read the same.
//
// AppShell now sets the per-route title from the map below, so the title the
// crawler saw in the HTML is the title that survives hydration and
// client-side navigation.
//
// The manifest stays the single source of truth: this file only mirrors it
// into Dart. The output is COMMITTED so the Docker build needs no extra
// stage — regenerate and commit whenever routes.mjs changes:
//
//     node tool/seo/gen_page_titles.mjs
// ─────────────────────────────────────────────────────────────────────────

import { writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, resolve } from 'node:path';

import { routes } from './routes.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const out = resolve(here, '../../lib/core/seo/page_titles.dart');

/// Dart single-quoted string literal.
const lit = (s) => `'${s.replace(/\\/g, '\\\\').replace(/'/g, "\\'").replace(/\$/g, '\\$')}'`;

const entries = routes
  .slice()
  .sort((a, b) => a.path.localeCompare(b.path))
  .map((r) => `  ${lit(r.path)}: ${lit(r.title)},`)
  .join('\n');

const dart = `// GENERATED FILE — DO NOT EDIT BY HAND.
//
// Source:    tool/seo/routes.mjs
// Regenerate: node tool/seo/gen_page_titles.mjs
//
// Mirrors the prerendered <title> of every SEO route so the title a crawler
// reads in the served HTML is the same one that survives Flutter hydration
// and client-side navigation. Without this, MaterialApp's \`title:\` overwrote
// every route's title with the brand name alone.
library;

/// Shown for any route not in the manifest (admin, account, deep links).
const String kBrandTitle = 'MavensFly Travel & Tours';

/// path → prerendered document title, generated from the SEO manifest.
const Map<String, String> kPageTitles = {
${entries}
};

/// Resolves the document title for [path].
///
/// Falls back to [kBrandTitle] for routes with no SEO entry, and tolerates a
/// trailing slash so '/tours' and '/tours/' agree.
String pageTitle(String path) {
  final exact = kPageTitles[path];
  if (exact != null) return exact;
  if (path.length > 1 && path.endsWith('/')) {
    final trimmed = kPageTitles[path.substring(0, path.length - 1)];
    if (trimmed != null) return trimmed;
  }
  return kBrandTitle;
}
`;

writeFileSync(out, dart);
console.log(`Wrote ${routes.length} page titles to lib/core/seo/page_titles.dart`);
