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
import { createHash } from 'node:crypto';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { BASE, TODAY, routes, NAV, FOOTER } from './routes.mjs';
import { promoRoutes } from './promo.mjs';
import { postRoutes } from './posts.mjs';
import { applyOverrides, fetchOverrides } from './overrides.mjs';

const root = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const buildDir = join(root, 'build', 'web');
const templatePath = join(buildDir, 'index.html');

if (!existsSync(templatePath)) {
  console.error('build/web/index.html not found — run `flutter build web --release` first.');
  process.exit(1);
}
/// Fences around everything this script injects, so a re-run can find and
/// remove its own previous output rather than nesting inside it.
const HEAD_MARK = 'mf-seo-head';
const BODY_MARK = 'mf-seo-body';

/// The template is build/web/index.html — which is ALSO the file this
/// script writes for the '/' route. Run it twice without an intervening
/// `flutter build web` and the second run treats the first run's output
/// as its template, baking the homepage's canonical, JSON-LD and body
/// copy into all 125 pages. Every page then declares itself a duplicate
/// of the homepage, which is about the most damaging thing a canonical
/// can say. The header comment said "run after flutter build web" and
/// nothing enforced it.
///
/// Fenced rather than matched structurally: route.body is arbitrary HTML
/// containing tables and lists, so a non-greedy match up to `</div>`
/// would stop at the first nested one and leave debris behind.
const unfence = (h, mark) =>
  h.replace(
    // Trailing newline included, or each run leaves one behind and the
    // file grows a byte at a time forever.
    new RegExp(`\\n?[ \\t]*<!--${mark}-->[\\s\\S]*?<!--/${mark}-->[ \\t]*\\n?`, 'g'),
    '',
  );

const BOOT_MARK = 'mf-boot-copy';

const stripInjected = (h) =>
  unfence(unfence(unfence(h, HEAD_MARK), BODY_MARK), BOOT_MARK);

const template = stripInjected(readFileSync(templatePath, 'utf8'));

const attr = (s) => s.replace(/&(?!amp;|lt;|gt;|quot;|#)/g, '&amp;').replace(/"/g, '&quot;');

/// Google renders roughly 155-160 characters of a meta description and
/// cuts the rest mid-word. Seventeen routes were running 165-178, so the
/// last clause — usually the one with the call to action in it — was
/// being thrown away.
///
/// Clamped here rather than in routes.mjs on purpose: this is the single
/// point every description passes through, so a long one written next
/// month is trimmed too instead of quietly regressing. Trimming happens
/// at a word boundary; a description cut mid-word reads as broken rather
/// than as truncated.
const MAX_DESC = 158;
const clampDesc = (s) => {
  const t = (s ?? '').trim();
  if (t.length <= MAX_DESC) return t;
  const cut = t.slice(0, MAX_DESC - 1);
  const at = cut.lastIndexOf(' ');
  // The full stop belongs in that character class: without it a cut
  // landing after a sentence produced "…Baku tours.…", which is what
  // Google was shown on every over-length route.
  return (at > MAX_DESC * 0.6 ? cut.slice(0, at) : cut).replace(/[\s,;:.—-]+$/, '') + '…';
};
const jsonld = (obj) => `<script type="application/ld+json">${JSON.stringify(obj).replaceAll('</', '<\\/')}</script>`;

function renderPage(route) {
  const url = BASE + (route.path === '/' ? '/' : route.path);
  let html = template;

  // web/index.html now carries the homepage canonical as the fallback
  // for routes the prerenderer never covers. Strip it here first: the
  // per-route canonical injected below would otherwise sit beside it
  // and crawlers would see TWO canonicals — the exact duplicate-
  // canonical fault this file's unfence logic exists to prevent.
  // (The template itself is stripped of injected fences at load, but
  // the fallback canonical is NOT fenced — it is source HTML — so it
  // needs this explicit removal.)
  html = html.replace(/<link rel="canonical"[^>]*>\n?/i, '');

  html = html.replace(/<title>[\s\S]*?<\/title>/, `<title>${attr(route.title)}</title>`);
  html = html.replace(/(<meta name="description" content=")[^"]*(">)/, `$1${attr(clampDesc(route.desc))}$2`);
  html = html.replace(/(<meta property="og:title" content=")[^"]*(">)/, `$1${attr(route.title)}$2`);
  html = html.replace(/(<meta property="og:description" content=")[^"]*(">)/, `$1${attr(clampDesc(route.desc))}$2`);
  html = html.replace(/(<meta property="og:url" content=")[^"]*(">)/, `$1${url}$2`);
  html = html.replace(/(<meta name="twitter:title" content=")[^"]*(">)/, `$1${attr(route.title)}$2`);
  html = html.replace(/(<meta name="twitter:description" content=")[^"]*(">)/, `$1${attr(clampDesc(route.desc))}$2`);

  const head = [
    `<link rel="canonical" href="${url}">`,
    // A campaign the CMS marks noindex says so on the page itself — an
    // ad landing page is for the people who click the ad, and the CMS
    // owns that decision, not this script.
    ...(route.noindex ? ['<meta name="robots" content="noindex">'] : []),
    ...(route.jsonld ?? []).map(jsonld),
  ].join('\n  ');
  html = html.replace('</head>', `  <!--${HEAD_MARK}-->\n  ${head}\n  <!--/${HEAD_MARK}-->\n</head>`);

  // Crawlable content, visible until the Flutter frame paints (the branded
  // splash overlays it for users; flutter-first-frame removes it).
  const seo =
    `<div id="mf-seo">` +
    NAV +
    `<h1>${route.h1}</h1>` +
    route.body +
    // Every page carries the full section footer, which is what gives
    // the twenty-two previously-orphaned routes an inbound link.
    FOOTER +
    `</div>`;
  html = html.replace(/<body>/, `<body>\n  <!--${BODY_MARK}-->\n  ${seo}\n  <!--/${BODY_MARK}-->\n`);

  // The splash carries this route's own headline and a working WhatsApp
  // link. It is the only thing a visitor can see or do while ~2.5 MB of
  // engine downloads, and it costs nothing: the text is already in this
  // document, and the link needs no JavaScript.
  //
  // Deliberately NOT route.body — the splash is a held breath, not the
  // page. One line of what this page is, one line of what to do next.
  const boot =
    `<div class="mf-boot">` +
    `<p class="mf-boot-title">${attr(route.h1)}</p>` +
    `<p class="mf-boot-sub">${attr(clampDesc(route.desc))}</p>` +
    // A campaign page's held-breath adds the two facts the ad promised:
    // the fare range and the booking window (see promo.mjs). Already
    // escaped there.
    (route.bootExtra ?? '') +
    `<a class="mf-boot-cta" href="https://wa.me/923257359610" rel="noopener">` +
    `<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 2a10 10 0 0 0-8.6 15.1L2 22l5-1.3A10 10 0 1 0 12 2Zm5.6 14.2c-.2.7-1.2 1.3-1.9 1.4-.5.1-1.1.1-1.8-.1a13 13 0 0 1-5.6-4.6c-.4-.6-1-1.5-1-2.9 0-1.3.7-2 1-2.3.2-.3.5-.3.7-.3h.5c.2 0 .4 0 .6.5l.8 2c.1.2.1.4 0 .6l-.4.5-.3.3c-.1.2-.2.3 0 .6.3.5.9 1.4 1.7 2 .9.8 1.7 1.1 2 1.2.2.1.4.1.5-.1l.8-.9c.2-.2.3-.2.6-.1l1.9.9c.3.1.4.2.5.3.1.2.1.7-.1 1.4Z"/></svg>` +
    `WhatsApp us now</a></div>`;
  html = html.replace(
    /<div class="mf-splash-anchor"><\/div>|(<div class="mf-bar"><\/div>)/,
    `<!--${BOOT_MARK}-->\n    ${boot}\n    <!--/${BOOT_MARK}-->\n    $1`);

  return html;
}

// Campaign pages join the same loop: fetched from the live CMS at build
// time (snapshot fallback), so the ad click's first paint is the
// campaign, not the homepage headline — see promo.mjs for the incident.
// Titles and descriptions are de-duplicated against the static
// manifest for the same reason the news posts are: check_meta hard-
// fails on a duplicate, and publishing a second campaign — especially
// via Duplicate, which copies the `seo` map verbatim — must not be
// able to stop a deploy.
const promos = await promoRoutes({
  takenTitles: routes.map((r) => r.title),
  takenDescs: routes.map((r) => r.desc),
});

// News posts, same idea and a bigger gap: /news/:id rendered from
// Firestore in the app and was prerendered NOWHERE, so every post ever
// written was invisible to Googlebot's first pass and to GPTBot,
// OAI-SearchBot, PerplexityBot and ClaudeBot entirely — none of which
// runs JavaScript, and all of which robots.txt already welcomes.
//
// Titles and descriptions are de-duplicated against the ones the static
// manifest already uses, because check_meta.mjs hard-fails on a
// duplicate and a person writing a blog post must not be able to stop a
// deploy.
const news = await postRoutes({
  // Campaigns included: they are already claimed by the time this runs.
  takenTitles: [...routes, ...promos].map((r) => r.title),
  takenDescs: [...routes, ...promos].map((r) => r.desc),
  baseUrl: BASE,
});
// The index links to every post. Without this each post is an ORPHAN by
// check_meta's rule — correctly: a page nothing links to is a page the
// crawler reaches only through the sitemap, if at all.
const withNewsIndex = news.indexLinks
  ? routes.map((r) => r.path === '/news'
    ? { ...r, body: r.body + '\n' + news.indexLinks }
    : r)
  : routes;
const assembled = [...withNewsIndex, ...promos, ...news.routes];

// Per-route title/description overrides from the console, applied last
// so they can reach a campaign or a post as well as a static page. An
// override that would break check_meta (too long, colliding) is clamped
// or dropped rather than allowed to fail the deploy — see overrides.mjs.
const overridden = applyOverrides(assembled, await fetchOverrides());
const allRoutes = overridden.routes;
if (overridden.applied.length) {
  console.log(`seo: ${overridden.applied.length} route(s) overridden `
    + `from the console — ${overridden.applied.join(', ')}`);
}
for (const s of overridden.skipped) {
  console.warn(`seo: override for ${s.path} NOT applied — ${s.why}`);
}

let count = 0;
for (const route of allRoutes) {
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

// ---------------------------------------------------------------- lastmod
//
// Every URL used to carry TODAY, so all 125 claimed to have changed on
// every build. That is exactly the pattern Google discounts: when
// lastmod is uniform it stops being evidence and the crawler falls back
// to its own judgement, which wastes the one honest signal a sitemap
// has for saying "this page really did change".
//
// So each route is fingerprinted over the content that actually reaches
// the page — title, description, h1, body, JSON-LD. The date only moves
// when the fingerprint does. tool/seo/lastmod.json holds the mapping and
// is committed, so the history survives across builds and machines.
//
// Inside Docker the write below lands in an ephemeral layer, which is
// correct: the committed manifest supplies the dates for unchanged
// routes, and a route whose content genuinely changed in that build
// legitimately gets the build date.
const manifestPath = join(dirname(fileURLToPath(import.meta.url)), 'lastmod.json');
const prev = existsSync(manifestPath)
  ? JSON.parse(readFileSync(manifestPath, 'utf8'))
  : {};

const fingerprint = (r) =>
  createHash('sha256')
    .update(
      JSON.stringify([r.title, r.desc, r.h1, r.body, r.jsonld ?? null]),
    )
    .digest('hex')
    .slice(0, 16);

const next = {};
const lastmodFor = (r) => {
  if (r.lastmod) return r.lastmod; // explicit override on the manifest entry
  const hash = fingerprint(r);
  const before = prev[r.path];
  const date = before && before.hash === hash ? before.date : TODAY;
  next[r.path] = { hash, date };
  return date;
};

const sitemap =
  '<?xml version="1.0" encoding="UTF-8"?>\n' +
  '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n' +
  allRoutes.filter((r) => !r.noindex).map((r) => `  <url><loc>${BASE}${r.path === '/' ? '/' : r.path}</loc><lastmod>${lastmodFor(r)}</lastmod></url>`).join('\n') +
  '\n</urlset>\n';
writeFileSync(manifestPath, JSON.stringify(next, null, 1) + '\n');
writeFileSync(join(buildDir, 'sitemap.xml'), sitemap);
writeFileSync(join(root, 'web', 'sitemap.xml'), sitemap);

console.log(`Prerendered ${count} routes into build/web (${promos.length} campaign, ${news.routes.length} news) + regenerated sitemap.xml (${allRoutes.filter((r) => !r.noindex).length} URLs).`);
