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
const SETS = {
  design: [
    { id: 'b1-home-first-screen', route: '/', kind: 'viewport', vps: ['mobile', 'small', 'tablet', 'desktop'] },
    { id: 'b1-home-option-b', route: '/', proposedRoute: '/option-b', kind: 'viewport', vps: ['mobile', 'small', 'tablet', 'desktop'], proposedOnly: true },
    { id: 'b2-menu', route: '/', kind: 'menu', vps: ['mobile'] },
    { id: 'b2-header', route: '/', kind: 'clip', clip: { x: 0, y: 0, width: 1440, height: 120 }, vps: ['desktop'] },
    { id: 'b2-footer', route: '/', kind: 'element', sel: 'footer', vps: ['mobile', 'desktop'] },
    { id: 'b3-trust', route: '/', kind: 'element', sel: '.trust', vps: ['mobile', 'desktop'] },
    { id: 'b3-packages', route: '/', kind: 'element', sel: '#packages', vps: ['mobile', 'tablet', 'desktop'] },
    { id: 'b4-tours', route: '/', kind: 'element', sel: '#tours', vps: ['mobile', 'desktop'] },
    { id: 'b5-visa-cards', route: '/visas', kind: 'element', sel: '#visaGrid', vps: ['mobile', 'desktop'], maxH: 1500 },
  ],
  fixes: [
    { id: 'a1-breadcrumb', route: '/umrah-packages', kind: 'clip', clip: { x: 0, y: 118, width: 390, height: 360 }, vps: ['mobile'] },
    { id: 'a1-breadcrumb', route: '/umrah-packages', kind: 'clip', clip: { x: 0, y: 118, width: 1440, height: 300 }, vps: ['desktop'] },
    { id: 'a2-visa-list', route: '/visas', kind: 'element', sel: '#visaGrid', vps: ['desktop'] },
    { id: 'a2-guide-list', route: '/faqs', kind: 'element', sel: '#guideList', vps: ['desktop'] },
    { id: 'a3-umrah-visa-form', route: '/visas/saudi-arabia-umrah', kind: 'element', sel: 'aside.side-card', vps: ['mobile', 'desktop'] },
    { id: 'a4-fee-note', route: '/visas/uae', kind: 'text', text: 'Indicative fee', vps: ['mobile'] },
    { id: 'a4-plan-note', route: '/plan', kind: 'text', text: 'WhatsApp message', vps: ['mobile'] },
  ],
  // batch 3: functional repairs a visitor can see (current = batch 2 copy, proposed = batch 3 copy)
  repairs: [
    { id: 'a5-book-now', route: '/umrah-packages', kind: 'element', sel: '#pkgList article', vps: ['mobile'] },
    { id: 'a5-book-now', route: '/umrah-packages', kind: 'element', sel: '#pkgList', vps: ['tablet', 'desktop'], maxH: 640 },
  ],
  // final screenshots of the built design (current = the site just before the design release, proposed = the release)
  final: [
    { id: 'b1-home-first-screen', route: '/', kind: 'viewport', vps: ['mobile', 'small', 'tablet', 'desktop'] },
    { id: 'b2-menu', route: '/', kind: 'menu', vps: ['mobile'] },
    { id: 'b2-header', route: '/', kind: 'clip', clip: { x: 0, y: 0, width: 1440, height: 120 }, vps: ['desktop'] },
    { id: 'b2-footer', route: '/', kind: 'element', sel: 'footer', vps: ['mobile', 'desktop'] },
    { id: 'b3-trust', route: '/', kind: 'element', sel: '.trust', vps: ['mobile', 'desktop'] },
    { id: 'b3-packages', route: '/', kind: 'element', sel: '#packages', vps: ['mobile', 'tablet', 'desktop'] },
    { id: 'b4-tours', route: '/', kind: 'element', sel: '#tours', vps: ['mobile', 'desktop'] },
    { id: 'b5-visa-cards', route: '/visas', kind: 'element', sel: '#visaGrid', vps: ['mobile', 'desktop'], maxH: 1500 },
    { id: 'f-inner-page', route: '/umrah-packages', kind: 'viewport', vps: ['mobile', 'tablet', 'desktop'] },
    { id: 'f-inner-menu', route: '/visas/uae', kind: 'menu', vps: ['mobile'] },
    { id: 'f-laptop-header', route: '/', kind: 'clip', clip: { x: 0, y: 0, width: 1280, height: 120 }, vps: ['laptop'] },
  ],
  // a proposed line of text: the paragraph that carries a phrase, with what sits just above it
  hajj: [
    { id: 'c1-hajj-note', route: '/hajj-packages', kind: 'around', text: 'has allocated Pakistan', above: 210, below: 24, vps: ['mobile'] },
  ],
};
const SHOTS = SETS[process.env.SET || 'design'];
VPS.laptop = { viewport: { width: 1280, height: 800 }, deviceScaleFactor: 1 };
VPS.small = { viewport: { width: 360, height: 800 }, isMobile: true, hasTouch: true, deviceScaleFactor: 2 };
(async () => {
  const b = await chromium.launch({ args: ['--no-sandbox'] });
  for (const [side, base] of [['current', CUR], ['proposed', NEW]]) {
    for (const s of SHOTS) for (const vp of s.vps) {
      if (s.proposedOnly && side === 'current') continue;
      const route = (side === 'proposed' && s.proposedRoute) || s.route;
      const ctx = await b.newContext({ ...VPS[vp], reducedMotion: 'reduce' });
      await ctx.route((u) => BLOCK.some((x) => x.test(u.href)), (x) => x.abort());
      const p = await ctx.newPage();
      await p.goto(base + route, { waitUntil: 'load' });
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
        else if (s.kind === 'text') {
          // the block that carries a given phrase, with a little context
          await p.addStyleTag({ content: '.tabbar,header.site,.topbar,.sheet,.sheet-backdrop{display:none!important}' });
          const el = p.locator(`xpath=//*[self::p or self::div or self::li][contains(normalize-space(.), "${s.text}")][not(.//p) and not(.//div)]`).first();
          if (await el.count()) await el.screenshot(opt); else { await p.screenshot(opt); console.log('  (phrase not on this side; first screen captured)'); }
        }
        else if (s.kind === 'around') {
          await p.addStyleTag({ content: '.tabbar,header.site,.topbar,.sheet,.sheet-backdrop,.sticky-cta{display:none!important}' });
          const el = p.locator(`xpath=//p[contains(normalize-space(.), "${s.text}")]`).first();
          const box = await el.boundingBox();
          const y = Math.max(0, box.y + await p.evaluate(() => window.scrollY) - s.above);
          await p.screenshot({ ...opt, fullPage: true, clip: { x: 0, y, width: VPS[vp].viewport.width, height: box.height + s.above + s.below } });
        }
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
