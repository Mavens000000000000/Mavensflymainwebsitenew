#!/usr/bin/env node
// Capture "current" and "proposed" screenshots of the same sections at phone,
// tablet and desktop width, for the owner's design approval pack.
// Both sides are local copies; nothing here touches production.
//
// Usage: node tool/enterprise_audit/design/capture_pairs.cjs <current_base> <proposed_base> <out_dir>
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');
const [CUR, NEW, OUT] = process.argv.slice(2);
fs.mkdirSync(OUT, { recursive: true });
const VPS = {
  mobile: { viewport: { width: 390, height: 844 }, isMobile: true, hasTouch: true, deviceScaleFactor: 2 },
  tablet: { viewport: { width: 768, height: 1024 }, isMobile: true, hasTouch: true, deviceScaleFactor: 1 },
  desktop: { viewport: { width: 1440, height: 900 }, deviceScaleFactor: 1 },
};
const BLOCK = [/googletagmanager\.com/, /google-analytics\.com/, /firestore\.googleapis\.com/, /api\.mavensflytravel\.com/];
// id, route, what to capture, which widths
const SHOTS = [
  { id: 'p1-home-first-screen', route: '/', kind: 'viewport', vps: ['mobile', 'tablet', 'desktop'] },
  { id: 'p2-menu', route: '/', kind: 'menu', vps: ['mobile'] },
  { id: 'p2-header', route: '/', kind: 'clip', clip: { x: 0, y: 0, width: 1440, height: 120 }, vps: ['desktop'] },
  { id: 'p2-footer', route: '/', kind: 'element', sel: 'footer', vps: ['mobile', 'desktop'] },
  { id: 'p3-trust', route: '/', kind: 'element', sel: '.trust', vps: ['mobile', 'desktop'] },
  { id: 'p3-packages', route: '/', kind: 'element', sel: '#packages', vps: ['mobile', 'tablet', 'desktop'] },
  { id: 'p4-tours', route: '/', kind: 'element', sel: '#tours', vps: ['mobile', 'desktop'] },
  { id: 'p5-visa-cards', route: '/visas', kind: 'element', sel: '#visaGrid', vps: ['mobile', 'desktop'], maxH: 1500 },
  { id: 'p6-breadcrumb', route: '/package/umrah-economy-15', kind: 'viewport', vps: ['mobile', 'desktop'] },
];
(async () => {
  const b = await chromium.launch({ args: ['--no-sandbox'] });
  for (const [side, base] of [['current', CUR], ['proposed', NEW]]) {
    for (const s of SHOTS) for (const vp of s.vps) {
      const ctx = await b.newContext({ ...VPS[vp], reducedMotion: 'reduce' });
      await ctx.route((u) => BLOCK.some((x) => x.test(u.href)), (x) => x.abort());
      const p = await ctx.newPage();
      await p.goto(base + s.route, { waitUntil: 'load' });
      await p.evaluate(async () => {
        const h = document.documentElement.scrollHeight;
        for (let y = 0; y < h; y += 700) { window.scrollTo(0, y); await new Promise((r) => setTimeout(r, 30)); }
        window.scrollTo(0, 0);
        await Promise.all([...document.images].map((im) => (im.complete ? null : new Promise((r) => { im.onload = im.onerror = r; setTimeout(r, 4000); }))));
        await document.fonts.ready;
      });
      await p.waitForTimeout(250);
      const file = path.join(OUT, `${s.id}--${side}-${vp}.jpg`);
      const opt = { path: file, type: 'jpeg', quality: 84 };
      try {
        if (s.kind === 'viewport') await p.screenshot(opt);
        else if (s.kind === 'clip') await p.screenshot({ ...opt, clip: s.clip });
        else if (s.kind === 'menu') { await p.click('#burger'); await p.waitForTimeout(300); await p.screenshot(opt); }
        else if (s.kind === 'element') {
          // hide fixed chrome so it is not painted over the section
          await p.addStyleTag({ content: '.tabbar,header.site,.topbar,.sheet,.sheet-backdrop,.sticky-cta{display:none!important}' });
          const el = p.locator(s.sel).first();
          const box = await el.boundingBox();
          if (s.maxH && box && box.height > s.maxH) {
            const y = box.y + await p.evaluate(() => window.scrollY);
            await p.screenshot({ ...opt, fullPage: true, clip: { x: 0, y, width: VPS[vp].viewport.width, height: s.maxH } });
          } else await el.screenshot(opt);
        }
        console.log('ok', path.basename(file));
      } catch (e) { console.log('ERR', path.basename(file), String(e.message).slice(0, 120)); }
      await ctx.close();
    }
  }
  await b.close();
})();
