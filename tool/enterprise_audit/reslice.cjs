#!/usr/bin/env node
// Screen-by-screen screenshots of the key templates, taken the way a visitor
// sees them: the page is scrolled one screen at a time and each screen is
// captured with the sticky header and bottom bar where they really sit.
//
// (A single tall "full page" capture draws sheets that are parked off-screen
// and fixed bars in the middle of the page, which no visitor ever sees.)
//
// Usage: node tool/enterprise_audit/reslice.cjs <shots_dir> [base_url]
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');
const shotsDir = process.argv[2];
const BASE = process.argv[3] || 'http://127.0.0.1:8188';
const KEY = ['/', '/umrah-packages', '/umrah-packages/15-days-umrah', '/umrah-packages/lahore', '/umrah-packages/family-umrah',
  '/package/umrah-economy-15', '/book/umrah-economy-15', '/hajj-packages', '/visas', '/visas/saudi-arabia-umrah',
  '/visas/uae', '/apply-visa/uae', '/tours', '/package/dubai-tour', '/destinations', '/destinations/dubai', '/guides',
  '/guides/ihram-guide', '/travel-agency-in-lahore', '/flights', '/hotels', '/transport', '/group-tickets', '/services',
  '/services/umrah-packages', '/about', '/contact', '/faqs', '/reviews', '/news', '/plan', '/track', '/account',
  '/travel-assistant', '/ramadan-offer', '/ramadan-umrah-packages-2027', '/umrah-cost-from-pakistan',
  '/umrah-visa-assistance', '/info/payment-methods', '/info/privacy-policy', '/info/refund-policy',
  '/info/terms-and-conditions', '/this-page-does-not-exist'];
const VIEWPORTS = {
  mobile: { viewport: { width: 390, height: 844 }, isMobile: true, hasTouch: true, deviceScaleFactor: 1 },
  tablet: { viewport: { width: 768, height: 1024 }, isMobile: true, hasTouch: true, deviceScaleFactor: 1 },
  desktop: { viewport: { width: 1440, height: 900 }, deviceScaleFactor: 1 },
};
const BLOCK = [/googletagmanager\.com/, /google-analytics\.com/, /analytics\.google\.com/, /doubleclick\.net/, /clarity\.ms/, /facebook\.(com|net)/, /firestore\.googleapis\.com/, /api\.mavensflytravel\.com/];
const slug = (r) => (r === '/' ? 'home' : r.slice(1).replace(/\//g, '__'));
(async () => {
  const browser = await chromium.launch({ args: ['--no-sandbox', '--disable-dev-shm-usage'] });
  const jobs = []; for (const r of KEY) for (const v of Object.keys(VIEWPORTS)) jobs.push([r, v]);
  let i = 0; let shots = 0;
  const worker = async () => {
    while (i < jobs.length) {
      const [route, vp] = jobs[i++];
      const ctx = await browser.newContext({ ...VIEWPORTS[vp], locale: 'en-PK', timezoneId: 'Asia/Karachi', reducedMotion: 'reduce' });
      await ctx.route((u) => BLOCK.some((b) => b.test(u.href)), (r) => r.abort());
      const page = await ctx.newPage();
      try {
        await page.goto(BASE + route, { waitUntil: 'load', timeout: 45000 });
        await page.evaluate(() => document.fonts && document.fonts.ready).catch(() => {});
        const vh = VIEWPORTS[vp].viewport.height;
        const total = await page.evaluate(() => document.documentElement.scrollHeight);
        // step slightly less than a screen so sticky bars do not hide a strip of content between captures
        const step = Math.round(vh * 0.8);
        let n = 0;
        for (let y = 0; y < total - 40 && n < 24; y += step, n++) {
          await page.evaluate((yy) => window.scrollTo(0, yy), y);
          await page.waitForTimeout(140);
          await page.screenshot({ path: path.join(shotsDir, `${slug(route)}--${vp}-s${String(n + 1).padStart(2, '0')}.jpg`), type: 'jpeg', quality: 76 });
          shots++;
        }
      } catch (e) { console.log('ERR', route, vp, String(e.message).slice(0, 100)); }
      await ctx.close();
    }
  };
  await Promise.all([worker(), worker(), worker()]);
  await browser.close();
  console.log('screens captured:', shots);
})();
