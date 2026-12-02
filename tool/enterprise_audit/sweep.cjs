#!/usr/bin/env node
// Browser sweep of every page of the MavensFLY public site on the LOCAL rig
// (tool/enterprise_audit/local_rig.sh). Measures what a visitor's browser
// actually renders at phone and desktop width, runs the axe accessibility
// rules, and takes screenshots.
//
// It runs against a local copy, never production, and blocks analytics and
// Firebase requests, so it cannot create leads, bookings or fake visits.
//
// Usage:
//   AXE=<path to axe.min.js> node tool/enterprise_audit/sweep.cjs <evidence_dir> <shots_dir> [base_url]
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');

const evDir = process.argv[2];
const shotsDir = process.argv[3];
const BASE = process.argv[4] || 'http://127.0.0.1:8188';
const axeSrc = fs.readFileSync(process.env.AXE, 'utf8');
const inv = JSON.parse(fs.readFileSync(path.join(evDir, 'inventory.json'), 'utf8'));
fs.mkdirSync(shotsDir, { recursive: true });

const KEY = ['/', '/umrah-packages', '/umrah-packages/15-days-umrah', '/umrah-packages/lahore', '/umrah-packages/family-umrah',
  '/package/umrah-economy-15', '/book/umrah-economy-15', '/hajj-packages', '/visas', '/visas/saudi-arabia-umrah',
  '/visas/uae', '/apply-visa/uae', '/tours', '/package/dubai-tour', '/destinations', '/destinations/dubai', '/guides',
  '/guides/ihram-guide', '/travel-agency-in-lahore', '/flights', '/hotels', '/transport', '/group-tickets', '/services',
  '/services/umrah-packages', '/about', '/contact', '/faqs', '/reviews', '/news', '/plan', '/track', '/account',
  '/travel-assistant', '/ramadan-offer', '/ramadan-umrah-packages-2027', '/umrah-cost-from-pakistan',
  '/umrah-visa-assistance', '/info/payment-methods', '/info/privacy-policy', '/info/refund-policy',
  '/info/terms-and-conditions', '/this-page-does-not-exist'];

const routes = Object.values(inv.pages).filter((p) => !p.is_redirect_stub && p.route !== '/404.html').map((p) => p.route).sort();
routes.push('/this-page-does-not-exist');

const VIEWPORTS = {
  mobile: { viewport: { width: 390, height: 844 }, isMobile: true, hasTouch: true, deviceScaleFactor: 1,
    userAgent: 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1' },
  tablet: { viewport: { width: 768, height: 1024 }, isMobile: true, hasTouch: true, deviceScaleFactor: 1 },
  desktop: { viewport: { width: 1440, height: 900 }, deviceScaleFactor: 1 },
};

const BLOCK = [/googletagmanager\.com/, /google-analytics\.com/, /analytics\.google\.com/, /doubleclick\.net/, /clarity\.ms/,
  /facebook\.(com|net)/, /firestore\.googleapis\.com/, /firebaseinstallations/, /identitytoolkit/, /api\.mavensflytravel\.com/,
  /googleadservices/, /tiktok\.com/, /snap\.licdn/];

const slug = (r) => (r === '/' ? 'home' : r.slice(1).replace(/\//g, '__'));

const MEASURE = () => {
  const vw = window.innerWidth; const vh = window.innerHeight;
  const de = document.documentElement;
  const vis = (el) => {
    const r = el.getBoundingClientRect(); if (r.width <= 0 || r.height <= 0) return false;
    const cs = getComputedStyle(el); return cs.visibility !== 'hidden' && cs.display !== 'none' && parseFloat(cs.opacity) > 0.01;
  };
  const sel = (el) => {
    if (!el || el === document.body) return 'body';
    let s = el.tagName.toLowerCase();
    if (el.id) return s + '#' + el.id;
    const c = (el.getAttribute('class') || '').trim().split(/\s+/).filter(Boolean).slice(0, 2).join('.');
    if (c) s += '.' + c;
    const p = el.parentElement;
    if (p && p !== document.body) {
      let ps = p.tagName.toLowerCase(); if (p.id) ps += '#' + p.id; else { const pc = (p.getAttribute('class') || '').trim().split(/\s+/).filter(Boolean)[0]; if (pc) ps += '.' + pc; }
      s = ps + ' > ' + s;
    }
    return s;
  };
  const txt = (el) => (el.innerText || el.getAttribute('aria-label') || el.value || '').replace(/\s+/g, ' ').trim().slice(0, 60);
  const clipped = (el) => { for (let p = el.parentElement; p && p !== document.body; p = p.parentElement) { const o = getComputedStyle(p).overflowX; if (o === 'auto' || o === 'scroll' || o === 'hidden' || o === 'clip') return true; } return false; };

  // horizontal overflow
  const overflowPx = Math.max(0, de.scrollWidth - de.clientWidth);
  const wide = [];
  if (overflowPx > 0) {
    for (const el of document.querySelectorAll('body *')) {
      const r = el.getBoundingClientRect();
      if (r.width > 0 && r.right > vw + 1 && vis(el) && !clipped(el)) { wide.push({ el: sel(el), right: Math.round(r.right), width: Math.round(r.width) }); if (wide.length >= 6) break; }
    }
  }

  // tap targets
  const targets = [...document.querySelectorAll('a[href], button, input:not([type=hidden]), select, textarea, [role=button], summary, label[for]')].filter(vis);
  let under24 = 0; let under44 = 0; let inlineLinks = 0; const small = [];
  for (const el of targets) {
    const r = el.getBoundingClientRect(); const cs = getComputedStyle(el);
    const inline = el.tagName === 'A' && cs.display === 'inline' && el.parentElement && (el.parentElement.innerText || '').trim().length > (el.innerText || '').trim().length + 8;
    if (inline) { inlineLinks++; continue; }
    const m = Math.min(r.width, r.height);
    if (m < 24) under24++;
    if (m < 44) { under44++; if (small.length < 12) small.push({ el: sel(el), text: txt(el), w: Math.round(r.width), h: Math.round(r.height) }); }
  }

  // typography + palette + shape language
  const sizes = {}; const families = {}; const weights = {}; const colors = {}; const bgs = {}; const radii = {}; const shadows = {};
  let tiny = 0; const tinySamples = []; let lineLong = 0;
  for (const el of document.querySelectorAll('body *')) {
    if (!vis(el)) continue;
    const cs = getComputedStyle(el);
    const bg = cs.backgroundColor; if (bg && bg !== 'rgba(0, 0, 0, 0)') bgs[bg] = (bgs[bg] || 0) + 1;
    const br = cs.borderTopLeftRadius; if (br && br !== '0px') radii[br] = (radii[br] || 0) + 1;
    if (cs.boxShadow && cs.boxShadow !== 'none') shadows[cs.boxShadow] = (shadows[cs.boxShadow] || 0) + 1;
    let own = '';
    for (const n of el.childNodes) if (n.nodeType === 3) own += n.textContent;
    own = own.replace(/\s+/g, ' ').trim();
    if (!own) continue;
    const fs = Math.round(parseFloat(cs.fontSize) * 10) / 10;
    sizes[fs] = (sizes[fs] || 0) + own.length;
    const fam = cs.fontFamily.split(',')[0].replace(/["']/g, '').trim(); families[fam] = (families[fam] || 0) + own.length;
    weights[cs.fontWeight] = (weights[cs.fontWeight] || 0) + own.length;
    colors[cs.color] = (colors[cs.color] || 0) + own.length;
    if (fs < 12) { tiny += own.length; if (tinySamples.length < 6) tinySamples.push({ el: sel(el), px: fs, text: own.slice(0, 50) }); }
    if (el.tagName === 'P' && own.length > 120) { const r = el.getBoundingClientRect(); const cpl = r.width / (fs * 0.5); if (cpl > 95) lineLong++; }
  }
  const top = (o, n) => Object.entries(o).sort((a, b) => b[1] - a[1]).slice(0, n).map(([k, v]) => ({ v: k, n: v }));

  // fixed / sticky chrome
  const fixed = [];
  for (const el of document.querySelectorAll('body *')) {
    const cs = getComputedStyle(el);
    if ((cs.position === 'fixed' || cs.position === 'sticky') && vis(el)) {
      const r = el.getBoundingClientRect();
      if (r.width * r.height > 1500) fixed.push({ el: sel(el), pos: cs.position, top: Math.round(r.top), bottom: Math.round(vh - r.bottom), w: Math.round(r.width), h: Math.round(r.height), z: cs.zIndex });
    }
  }
  // only the part of a bar that is actually on screen counts (sheets parked off-screen do not)
  const onScreen = (f) => Math.max(0, Math.min(vh, f.top + f.h) - Math.max(0, f.top));
  const fixedCover = fixed.filter((f) => f.w > vw * 0.6).reduce((a, f) => a + onScreen(f), 0);

  // first viewport
  const fold = [];
  for (const el of targets) {
    const r = el.getBoundingClientRect();
    if (r.top < vh && r.bottom > 0 && r.left < vw && r.right > 0 && fold.length < 30) {
      fold.push({ tag: el.tagName.toLowerCase(), text: txt(el), href: (el.getAttribute('href') || '').slice(0, 70), cls: (el.getAttribute('class') || '').slice(0, 40), y: Math.round(r.top), w: Math.round(r.width), h: Math.round(r.height) });
    }
  }
  const h1 = document.querySelector('h1');
  const h1r = h1 ? h1.getBoundingClientRect() : null;

  // images
  const imgs = [...document.images].map((im) => {
    const r = im.getBoundingClientRect();
    return { src: (im.currentSrc || im.src || '').replace(location.origin, '').slice(0, 80), nat: [im.naturalWidth, im.naturalHeight], shown: [Math.round(r.width), Math.round(r.height)],
      attrs: !!(im.getAttribute('width') && im.getAttribute('height')), loading: im.getAttribute('loading') || '', prio: im.getAttribute('fetchpriority') || '',
      inFold: r.top < vh && r.bottom > 0, broken: im.complete && im.naturalWidth === 0, alt: (im.getAttribute('alt') || '').slice(0, 60) };
  });
  const bgImgs = [];
  for (const el of document.querySelectorAll('body *')) {
    const b = getComputedStyle(el).backgroundImage;
    if (b && b.includes('url(')) { const r = el.getBoundingClientRect(); bgImgs.push({ el: sel(el), url: b.replace(/.*url\(["']?([^"')]+).*/, '$1').replace(location.origin, '').slice(0, 80), shown: [Math.round(r.width), Math.round(r.height)], inFold: r.top < vh && r.bottom > 0 }); }
  }

  // headings order
  const hs = [...document.querySelectorAll('h1,h2,h3,h4,h5,h6')].filter(vis).map((h) => +h.tagName[1]);
  let skips = 0; for (let i = 1; i < hs.length; i++) if (hs[i] - hs[i - 1] > 1) skips++;

  // perf entries (local server: use for element identity and layout shift, not for speed)
  const nav = performance.getEntriesByType('navigation')[0];
  const res = performance.getEntriesByType('resource');
  const byType = {}; let extHosts = {};
  for (const r of res) {
    const t = r.initiatorType; byType[t] = byType[t] || { n: 0, bytes: 0 }; byType[t].n++; byType[t].bytes += r.transferSize || r.encodedBodySize || 0;
    try { const h = new URL(r.name).host; if (h !== location.host) extHosts[h] = (extHosts[h] || 0) + 1; } catch (e) { /* ignore */ }
  }

  return {
    title: document.title, renderedMainWords: ((document.querySelector('main') || document.body).innerText || '').split(/\s+/).filter(Boolean).length, docHeight: de.scrollHeight, screens: Math.round((de.scrollHeight / vh) * 10) / 10,
    overflowPx, wide, targets: targets.length, under24, under44, inlineLinks, small,
    fontSizes: top(sizes, 12), families: top(families, 6), weights: top(weights, 8), colors: top(colors, 10), backgrounds: top(bgs, 12),
    radii: top(radii, 10), shadows: top(shadows, 6).map((s) => ({ v: s.v.slice(0, 90), n: s.n })),
    tinyChars: tiny, tinySamples, longLineParas: lineLong,
    fixed, fixedCoverPx: fixedCover, fixedCoverPct: Math.round((fixedCover / vh) * 100),
    fold, h1: h1 ? { text: txt(h1), y: Math.round(h1r.top), visibleInFold: h1r.top < vh && h1r.bottom > 0, px: parseFloat(getComputedStyle(h1).fontSize) } : null,
    imgs, bgImgs, headingSkips: skips, headingLevels: hs.join(''),
    domNodes: document.getElementsByTagName('*').length,
    nav: nav ? { dcl: Math.round(nav.domContentLoadedEventEnd), load: Math.round(nav.loadEventEnd), htmlBytes: nav.decodedBodySize } : null,
    resources: byType, externalHosts: extHosts,
    lcp: window.__lcp || null, cls: Math.round((window.__cls || 0) * 1000) / 1000, clsSources: window.__clsSrc || [],
  };
};

const INIT = () => {
  window.__cls = 0; window.__clsSrc = [];
  try {
    new PerformanceObserver((l) => { for (const e of l.getEntries()) { const el = e.element; window.__lcp = { t: Math.round(e.startTime), size: Math.round(e.size), tag: el ? el.tagName.toLowerCase() : '', cls: el ? (el.getAttribute('class') || '') : '', url: (e.url || '').replace(location.origin, '').slice(0, 90), text: el ? (el.innerText || '').slice(0, 60) : '' }; } }).observe({ type: 'largest-contentful-paint', buffered: true });
    new PerformanceObserver((l) => { for (const e of l.getEntries()) { if (!e.hadRecentInput) { window.__cls += e.value; for (const s of (e.sources || [])) { const n = s.node; if (n && n.tagName && window.__clsSrc.length < 5) window.__clsSrc.push(n.tagName.toLowerCase() + '.' + (n.getAttribute('class') || '').split(' ')[0]); } } } }).observe({ type: 'layout-shift', buffered: true });
  } catch (e) { /* older engine */ }
};

async function visit(browser, route, vpName, out) {
  const ctx = await browser.newContext({ ...VIEWPORTS[vpName], locale: 'en-PK', timezoneId: 'Asia/Karachi' });
  await ctx.route((u) => BLOCK.some((b) => b.test(u.href)), (r) => r.abort());
  await ctx.addInitScript(INIT);
  const page = await ctx.newPage();
  const rec = { consoleErrors: [], pageErrors: [], failed: [], bad: [] };
  page.on('console', (m) => {
    if (m.type() !== 'error' || rec.consoleErrors.length >= 8) return;
    const src = (m.location() && m.location().url) || '';
    if (BLOCK.some((b) => b.test(src))) return; // our own blocking of analytics, not a site error
    rec.consoleErrors.push((m.text() + (src ? ' [' + src.slice(0, 100) + ']' : '')).slice(0, 260));
  });
  page.on('pageerror', (e) => { if (rec.pageErrors.length < 8) rec.pageErrors.push(String(e.message).slice(0, 200)); });
  page.on('requestfailed', (r) => { const u = r.url(); if (!BLOCK.some((b) => b.test(u)) && rec.failed.length < 8) rec.failed.push(u.slice(0, 120) + ' ' + (r.failure()?.errorText || '')); });
  page.on('response', (r) => { if (r.status() >= 400 && r.url() !== BASE + route && rec.bad.length < 8) rec.bad.push(r.status() + ' ' + r.url().slice(0, 120)); });
  try {
    const resp = await page.goto(BASE + route, { waitUntil: 'load', timeout: 45000 });
    rec.status = resp ? resp.status() : null;
    await page.evaluate(() => document.fonts && document.fonts.ready).catch(() => {});
    await page.waitForTimeout(500);
    Object.assign(rec, await page.evaluate(MEASURE));
    const s = slug(route);
    await page.screenshot({ path: path.join(shotsDir, `${s}--${vpName}-fold.jpg`), type: 'jpeg', quality: 78 });
    if (KEY.includes(route)) {
      await page.screenshot({ path: path.join(shotsDir, `${s}--${vpName}-full.jpg`), type: 'jpeg', quality: 72, fullPage: true });
      // readable slices of the full page (two viewport heights each)
      const vh = VIEWPORTS[vpName].viewport.height; const vw = VIEWPORTS[vpName].viewport.width;
      const sliceH = vpName === 'desktop' ? vh * 2 : vh * 2;
      const total = rec.docHeight; let i = 0;
      for (let y = 0; y < total && i < 12; y += sliceH, i++) {
        const h = Math.min(sliceH, total - y);
        if (h < 80) break;
        await page.screenshot({ path: path.join(shotsDir, `${s}--${vpName}-s${String(i + 1).padStart(2, '0')}.jpg`), type: 'jpeg', quality: 76, fullPage: true, clip: { x: 0, y, width: vw, height: h } });
      }
      rec.slices = i;
    }
    if (vpName === 'mobile') {
      await page.addScriptTag({ content: axeSrc });
      const ax = await page.evaluate(async () => {
        const r = await window.axe.run(document, { runOnly: { type: 'tag', values: ['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa', 'wcag22aa', 'best-practice'] }, resultTypes: ['violations'] });
        return r.violations.map((v) => ({ id: v.id, impact: v.impact, help: v.help, tags: v.tags.filter((t) => /^wcag|best/.test(t)).slice(0, 4), nodes: v.nodes.length,
          samples: v.nodes.slice(0, 3).map((n) => ({ target: String(n.target[0]).slice(0, 90), html: n.html.slice(0, 140), why: (n.failureSummary || '').replace(/\s+/g, ' ').slice(0, 220) })) }));
      });
      rec.axe = ax;
    }
  } catch (e) {
    rec.error = String(e.message).slice(0, 200);
  }
  await ctx.close();
  (out[route] ||= {})[vpName] = rec;
}

(async () => {
  if (process.env.REPORT_ONLY) { report(JSON.parse(fs.readFileSync(path.join(evDir, 'sweep.json'), 'utf8'))); return; }
  const browser = await chromium.launch({ args: ['--no-sandbox', '--disable-dev-shm-usage'] });
  const out = {};
  const jobs = [];
  for (const r of routes) { jobs.push([r, 'mobile']); jobs.push([r, 'desktop']); if (KEY.includes(r)) jobs.push([r, 'tablet']); }
  let idx = 0; let done = 0;
  const worker = async () => { while (idx < jobs.length) { const [r, v] = jobs[idx++]; await visit(browser, r, v, out); if (++done % 40 === 0) console.log(`${done}/${jobs.length}`); } };
  await Promise.all([worker(), worker(), worker()]);
  await browser.close();
  fs.writeFileSync(path.join(evDir, 'sweep.json'), JSON.stringify(out, null, 1));
  report(out);
})();

function report(out) {
  // ---- markdown summary ---------------------------------------------------
  const L = ['# MavensFLY public website — browser sweep\n',
    `Every real page (${routes.length}) opened in Chromium at 390x844 (phone) and 1440x900 (desktop); ${KEY.length} key templates also at 768x1024 (tablet).`,
    'Run against a local copy served by the site\'s own nginx config, byte-identical to production at the time of the run. Analytics and Firebase requests were blocked, so nothing was written anywhere.',
    'Generated by `tool/enterprise_audit/sweep.cjs`. Facts only.\n'];
  const all = Object.entries(out);
  const m = (r) => out[r].mobile || {}; const d = (r) => out[r].desktop || {};
  const errs = all.filter(([, v]) => Object.values(v).some((x) => x.error));
  L.push(`## Load failures (${errs.length})\n`); for (const [r, v] of errs) L.push(`- \`${r}\`: ` + Object.entries(v).filter(([, x]) => x.error).map(([k, x]) => `${k}: ${x.error}`).join('; ')); L.push('');
  const ce = all.filter(([, v]) => Object.values(v).some((x) => (x.consoleErrors || []).length || (x.pageErrors || []).length || (x.failed || []).length || (x.bad || []).length));
  L.push(`## Pages with console errors, script errors or failed requests (${ce.length})\n`);
  for (const [r, v] of ce) { const x = v.mobile || v.desktop; L.push(`- \`${r}\`: ` + [...(x.pageErrors || []).map((e) => 'script error: ' + e), ...(x.consoleErrors || []).map((e) => 'console: ' + e), ...(x.bad || []).map((e) => 'HTTP ' + e), ...(x.failed || []).map((e) => 'failed: ' + e)].slice(0, 5).join(' | ')); }
  L.push('');
  for (const vp of ['mobile', 'tablet', 'desktop']) {
    const of = all.filter(([, v]) => v[vp] && v[vp].overflowPx > 0);
    L.push(`## Horizontal overflow at ${vp} width (${of.length} pages)\n`);
    for (const [r, v] of of) L.push(`- \`${r}\`: ${v[vp].overflowPx}px wider than the screen; first offenders: ` + (v[vp].wide || []).slice(0, 3).map((w) => `\`${w.el}\` (right edge ${w.right}px)`).join(', '));
    L.push('');
  }
  L.push('## Phone: page length, tap targets, small text, fixed bars\n');
  L.push('| Page | Screens long | Tap targets | Under 44px | Under 24px | Text under 12px (chars) | Sticky header + fixed bars cover | H1 in first screen | Layout shift | Largest paint element |');
  L.push('|---|---|---|---|---|---|---|---|---|---|');
  for (const [r] of all) { const x = m(r); if (!x.title) continue; L.push(`| \`${r}\` | ${x.screens} | ${x.targets} | ${x.under44} | ${x.under24} | ${x.tinyChars} | ${x.fixedCoverPct}% | ${x.h1 ? (x.h1.visibleInFold ? 'yes' : 'NO') : 'no h1'} | ${x.cls} | ${x.lcp ? (x.lcp.tag + (x.lcp.url ? ' ' + x.lcp.url : ' "' + (x.lcp.text || '').slice(0, 30) + '"')) : ''} |`); }
  L.push('');
  // axe roll-up
  const rules = {};
  for (const [r] of all) for (const v of (m(r).axe || [])) { const k = v.id; rules[k] = rules[k] || { impact: v.impact, help: v.help, tags: v.tags, pages: 0, nodes: 0, sample: null, where: [] }; rules[k].pages++; rules[k].nodes += v.nodes; if (!rules[k].sample) rules[k].sample = { page: r, ...v.samples[0] }; if (rules[k].where.length < 8) rules[k].where.push(r); }
  L.push('## Accessibility rules failed (axe-core, phone width)\n');
  L.push('| Rule | Impact | What it means | Pages | Elements | Example |'); L.push('|---|---|---|---|---|---|');
  for (const [k, v] of Object.entries(rules).sort((a, b) => b[1].pages - a[1].pages)) L.push(`| \`${k}\` | ${v.impact} | ${v.help} | ${v.pages} | ${v.nodes} | \`${v.sample.page}\`: \`${(v.sample.html || '').replace(/\|/g, '\\|').replace(/`/g, "'")}\` |`);
  L.push('');
  for (const [k, v] of Object.entries(rules)) { L.push(`- \`${k}\` — ${v.sample.why}`); }
  L.push('');
  // design language actually rendered (home, mobile + desktop)
  const agg = (key, vp) => { const o = {}; for (const [r] of all) for (const e of ((out[r][vp] || {})[key] || [])) o[e.v] = (o[e.v] || 0) + e.n; return Object.entries(o).sort((a, b) => b[1] - a[1]); };
  L.push('## Design language actually rendered across all pages (phone)\n');
  L.push('- Font sizes (px, by characters of text): ' + agg('fontSizes', 'mobile').slice(0, 20).map(([k, n]) => `${k} (${n})`).join(', '));
  L.push('- Font families: ' + agg('families', 'mobile').slice(0, 6).map(([k, n]) => `${k} (${n})`).join(', '));
  L.push('- Font weights: ' + agg('weights', 'mobile').slice(0, 8).map(([k, n]) => `${k} (${n})`).join(', '));
  L.push('- Text colours: ' + agg('colors', 'mobile').slice(0, 14).map(([k, n]) => `${k} (${n})`).join(', '));
  L.push('- Background colours: ' + agg('backgrounds', 'mobile').slice(0, 16).map(([k, n]) => `${k} (${n})`).join(', '));
  L.push('- Corner radii: ' + agg('radii', 'mobile').slice(0, 12).map(([k, n]) => `${k} (${n})`).join(', '));
  L.push('- Shadows: ' + agg('shadows', 'mobile').slice(0, 8).map(([k, n]) => `\`${k}\` (${n})`).join(', '));
  L.push('');
  L.push('## Desktop font sizes\n');
  L.push('- ' + agg('fontSizes', 'desktop').slice(0, 20).map(([k, n]) => `${k} (${n})`).join(', '));
  L.push('');
  // images
  const big = [];
  for (const [r] of all) for (const im of (m(r).imgs || [])) if (im.nat[0] && im.shown[0] && im.nat[0] > im.shown[0] * 2.2) big.push({ r, ...im });
  const uniq = {}; for (const b of big) { const k = b.src; uniq[k] = uniq[k] || { ...b, pages: 0 }; uniq[k].pages++; }
  L.push('## Images much larger than the size they are shown at on a phone\n');
  for (const v of Object.values(uniq).sort((a, b) => b.pages - a.pages).slice(0, 30)) L.push(`- \`${v.src}\`: file ${v.nat[0]}x${v.nat[1]}, shown ${v.shown[0]}x${v.shown[1]} on a 390px screen (${v.pages} pages, e.g. \`${v.r}\`)`);
  L.push('');
  const noDim = {}; for (const [r] of all) for (const im of (m(r).imgs || [])) if (!im.attrs) noDim[im.src] = (noDim[im.src] || 0) + 1;
  L.push(`## Images without width and height attributes: ${Object.keys(noDim).length} distinct files\n`);
  const eager = {}; for (const [r] of all) for (const im of (m(r).imgs || [])) if (!im.inFold && im.loading !== 'lazy') eager[im.src] = (eager[im.src] || 0) + 1;
  L.push(`## Below-the-fold images not lazy-loaded: ${Object.keys(eager).length} distinct files\n`);
  for (const [k, n] of Object.entries(eager).sort((a, b) => b[1] - a[1]).slice(0, 15)) L.push(`- \`${k}\` on ${n} pages`);
  L.push('');
  L.push('## Words in the HTML file against words visible when the page first renders\n');
  L.push('A positive difference means scripts ADD text that is not in the HTML (a crawler that does not run scripts will not see it). A negative difference means text that is in the HTML but hidden until the visitor opens something (accordions, later form steps, closed sheets); crawlers can read it, visitors must act to see it.\n');
  const js = [];
  for (const [r] of all) { const pg = inv.pages[r]; const x = m(r); if (!pg || !x.renderedMainWords) continue; const diff = x.renderedMainWords - pg.words_main; if (Math.abs(diff) > Math.max(40, pg.words_main * 0.15)) js.push([r, pg.words_main, x.renderedMainWords, diff]); }
  js.sort((a, b) => Math.abs(b[3]) - Math.abs(a[3]));
  L.push('| Page | Words in HTML | Words rendered | Difference |'); L.push('|---|---|---|---|');
  for (const j of js.slice(0, 60)) L.push(`| \`${j[0]}\` | ${j[1]} | ${j[2]} | ${j[3] > 0 ? '+' : ''}${j[3]} |`);
  L.push('', `${js.length} pages differ by more than 15%.`, '');
  L.push('## First screen on a phone: what a visitor can tap (key pages)\n');
  for (const r of KEY) { const x = m(r); if (!x.fold) continue; L.push(`- \`${r}\` — H1 "${x.h1 ? x.h1.text : ''}" at y=${x.h1 ? x.h1.y : ''}: ` + x.fold.filter((f) => f.text).slice(0, 14).map((f) => `"${f.text}"`).join(', ')); }
  L.push('');
  fs.writeFileSync(path.join(evDir, 'SWEEP.md'), L.join('\n') + '\n');
  console.log('done', Object.keys(out).length, 'routes');
}
