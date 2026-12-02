#!/usr/bin/env node
// Before/after regression check for the public site.
//
// Opens every page of two locally served copies (the current site and a
// candidate branch) at phone and desktop width, and records for each:
// a full-page screenshot, the visible text, the page title, every link target,
// console errors and failed requests. `regress_compare.py` then compares the
// two sets pixel by pixel and text by text.
//
// Used to prove that a technical fix changed nothing a visitor can see.
// Local copies only; analytics and Firebase are blocked.
//
// Usage: node tool/enterprise_audit/regress.cjs <routes.json> <base_url> <out_dir> [route-filter-regex]
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');

const routes = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
const BASE = process.argv[3];
const outDir = process.argv[4];
const filter = process.argv[5] ? new RegExp(process.argv[5]) : null;
fs.mkdirSync(outDir, { recursive: true });

const VIEWPORTS = {
  mobile: { viewport: { width: 390, height: 844 }, isMobile: true, hasTouch: true, deviceScaleFactor: 1 },
  desktop: { viewport: { width: 1440, height: 900 }, deviceScaleFactor: 1 },
};
const BLOCK = [/googletagmanager\.com/, /google-analytics\.com/, /analytics\.google\.com/, /doubleclick\.net/, /clarity\.ms/,
  /facebook\.(com|net)/, /firestore\.googleapis\.com/, /firebaseinstallations/, /identitytoolkit/, /api\.mavensflytravel\.com/];
const slug = (r) => (r === '/' ? 'home' : r.slice(1).replace(/\//g, '__'));

async function visit(browser, route, vp, out) {
  const ctx = await browser.newContext({ ...VIEWPORTS[vp], locale: 'en-PK', timezoneId: 'Asia/Karachi', reducedMotion: 'reduce' });
  await ctx.route((u) => BLOCK.some((b) => b.test(u.href)), (r) => r.abort());
  // freeze the clock-dependent bits so both copies render the same moment
  await ctx.addInitScript(() => {
    const fixed = new Date('2026-12-02T10:00:00+05:00').getTime();
    const RealDate = Date;
    // eslint-disable-next-line no-global-assign
    Date = class extends RealDate { constructor(...a) { if (a.length) super(...a); else super(fixed); } static now() { return fixed; } };
    Math.random = () => 0.42;
  });
  const page = await ctx.newPage();
  const rec = { consoleErrors: [], failed: [], bad: [] };
  page.on('console', (m) => { const src = (m.location() && m.location().url) || ''; if (m.type() === 'error' && !BLOCK.some((b) => b.test(src))) rec.consoleErrors.push(m.text().slice(0, 160)); });
  page.on('pageerror', (e) => rec.consoleErrors.push('pageerror: ' + String(e.message).slice(0, 160)));
  page.on('requestfailed', (r) => { if (!BLOCK.some((b) => b.test(r.url()))) rec.failed.push(r.url().replace(BASE, '').slice(0, 120)); });
  page.on('response', (r) => { if (r.status() >= 400 && r.url() !== BASE + route) rec.bad.push(r.status() + ' ' + r.url().replace(BASE, '').slice(0, 120)); });
  try {
    const resp = await page.goto(BASE + route, { waitUntil: 'load', timeout: 45000 });
    rec.status = resp ? resp.status() : null;
    await page.addStyleTag({ content: '*,*::before,*::after{animation:none!important;transition:none!important;scroll-behavior:auto!important;caret-color:transparent!important}' });
    // trigger lazy images, then return to the top
    await page.evaluate(async () => {
      const h = document.documentElement.scrollHeight;
      for (let y = 0; y < h; y += 600) { window.scrollTo(0, y); await new Promise((r) => setTimeout(r, 25)); }
      window.scrollTo(0, 0);
      await Promise.all([...document.images].map((im) => (im.complete ? null : new Promise((r) => { im.onload = im.onerror = r; setTimeout(r, 4000); }))));
      if (document.fonts && document.fonts.ready) await document.fonts.ready;
    });
    await page.waitForTimeout(250);
    const data = await page.evaluate(() => ({
      title: document.title,
      text: (document.body.innerText || '').replace(/[ \t]+/g, ' ').replace(/\n{2,}/g, '\n').trim(),
      links: [...document.querySelectorAll('a[href]')].map((a) => a.getAttribute('href')),
      imgs: [...document.images].map((im) => [im.getAttribute('src'), im.naturalWidth > 0, Math.round(im.getBoundingClientRect().width), Math.round(im.getBoundingClientRect().height)]),
      height: document.documentElement.scrollHeight,
      overflow: Math.max(0, document.documentElement.scrollWidth - document.documentElement.clientWidth),
      // layout and style of every visible element: independent of text anti-aliasing noise
      geom: [...document.querySelectorAll('body *')].filter((el) => { const r = el.getBoundingClientRect(); return r.width > 0 && r.height > 0; }).map((el) => {
        const r = el.getBoundingClientRect(); const cs = getComputedStyle(el);
        return [el.tagName.toLowerCase() + (el.id ? '#' + el.id : '') + (el.classList[0] ? '.' + el.classList[0] : ''),
          Math.round(r.left), Math.round(r.top + window.scrollY), Math.round(r.width), Math.round(r.height),
          cs.color, cs.backgroundColor, cs.fontSize, cs.fontWeight, cs.fontFamily.split(',')[0], cs.display, cs.visibility, cs.opacity,
          cs.borderTopLeftRadius, cs.borderTopWidth + ' ' + cs.borderTopColor, cs.boxShadow === 'none' ? '' : cs.boxShadow, cs.textAlign, cs.lineHeight,
          cs.backgroundImage === 'none' ? '' : cs.backgroundImage.replace(location.origin, ''), cs.objectFit,
          el.tagName === 'IMG' ? (el.currentSrc || '').replace(location.origin, '') : ''].join('|');
      }),
    }));
    Object.assign(rec, data);
    await page.screenshot({ path: path.join(outDir, `${slug(route)}--${vp}.png`), fullPage: true });
  } catch (e) { rec.error = String(e.message).slice(0, 200); }
  await ctx.close();
  (out[route] ||= {})[vp] = rec;
}

(async () => {
  // flags that make text rasterisation repeatable between runs
  const browser = await chromium.launch({ args: ['--no-sandbox', '--disable-dev-shm-usage', '--font-render-hinting=none',
    '--disable-font-subpixel-positioning', '--disable-lcd-text', '--force-color-profile=srgb', '--disable-gpu', '--disable-skia-runtime-opts'] });
  const out = {};
  const jobs = [];
  for (const r of routes) { if (filter && !filter.test(r)) continue; jobs.push([r, 'mobile']); jobs.push([r, 'desktop']); }
  let i = 0;
  const worker = async () => { while (i < jobs.length) { const [r, v] = jobs[i++]; await visit(browser, r, v, out); } };
  await Promise.all([worker(), worker()]);
  await browser.close();
  fs.writeFileSync(path.join(outDir, 'pages.json'), JSON.stringify(out));
  console.log('captured', jobs.length, 'views into', outDir);
})();
