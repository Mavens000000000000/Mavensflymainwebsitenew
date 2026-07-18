// Prerenders SEO pages for every marketing route.
//
// Firebase Hosting serves an exact-match static file BEFORE applying SPA
// rewrites, so writing build/web/<route>/index.html gives each URL real
// crawlable HTML (unique title, meta, canonical, JSON-LD, content) while the
// Flutter app still boots and takes over for users.
//
// Run AFTER `flutter build web --release`:
//   node tool/seo/prerender.mjs
//
// Also regenerates sitemap.xml (build output + web/ source) from the manifest.

import { readFileSync, writeFileSync, mkdirSync, existsSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { BASE, TODAY, routes, NAV } from './routes.mjs';

const root = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const buildDir = join(root, 'build', 'web');
const templatePath = join(buildDir, 'index.html');

if (!existsSync(templatePath)) {
  console.error('build/web/index.html not found — run `flutter build web --release` first.');
  process.exit(1);
}
const template = readFileSync(templatePath, 'utf8');

const attr = (s) => s.replace(/&(?!amp;|lt;|gt;|quot;|#)/g, '&amp;').replace(/"/g, '&quot;');
const jsonld = (obj) => `<script type="application/ld+json">${JSON.stringify(obj).replaceAll('</', '<\\/')}</script>`;

function renderPage(route) {
  const url = BASE + (route.path === '/' ? '/' : route.path);
  let html = template;

  html = html.replace(/<title>[\s\S]*?<\/title>/, `<title>${attr(route.title)}</title>`);
  html = html.replace(/(<meta name="description" content=")[^"]*(">)/, `$1${attr(route.desc)}$2`);
  html = html.replace(/(<meta property="og:title" content=")[^"]*(">)/, `$1${attr(route.title)}$2`);
  html = html.replace(/(<meta property="og:description" content=")[^"]*(">)/, `$1${attr(route.desc)}$2`);
  html = html.replace(/(<meta property="og:url" content=")[^"]*(">)/, `$1${url}$2`);
  html = html.replace(/(<meta name="twitter:title" content=")[^"]*(">)/, `$1${attr(route.title)}$2`);
  html = html.replace(/(<meta name="twitter:description" content=")[^"]*(">)/, `$1${attr(route.desc)}$2`);

  const head = [`<link rel="canonical" href="${url}">`, ...(route.jsonld ?? []).map(jsonld)].join('\n  ');
  html = html.replace('</head>', `  ${head}\n</head>`);

  // Crawlable content, visible until the Flutter frame paints (the branded
  // splash overlays it for users; flutter-first-frame removes it).
  const seo =
    `<div id="mf-seo">` +
    NAV +
    `<h1>${route.h1}</h1>` +
    route.body +
    `</div>`;
  html = html.replace(/<body>/, `<body>\n  ${seo}\n`);

  return html;
}

let count = 0;
for (const route of routes) {
  const html = renderPage(route);
  if (route.path === '/') {
    writeFileSync(templatePath, html);
  } else {
    const dir = join(buildDir, ...route.path.split('/').filter(Boolean));
    mkdirSync(dir, { recursive: true });
    writeFileSync(join(dir, 'index.html'), html);
  }
  count++;
}

const sitemap =
  '<?xml version="1.0" encoding="UTF-8"?>\n' +
  '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n' +
  routes.map((r) => `  <url><loc>${BASE}${r.path === '/' ? '/' : r.path}</loc><lastmod>${r.lastmod ?? TODAY}</lastmod></url>`).join('\n') +
  '\n</urlset>\n';
writeFileSync(join(buildDir, 'sitemap.xml'), sitemap);
writeFileSync(join(root, 'web', 'sitemap.xml'), sitemap);

console.log(`Prerendered ${count} routes into build/web + regenerated sitemap.xml (${routes.length} URLs).`);
