// Today-versus-proposed screenshots of the booking and visa forms at the moment after Submit,
// for the approval pack (item A6). Saves are SIMULATED with the site's own test switch
// (window.__MF_FIREBASE_STUB__): nothing leaves the browser. Local copies only.
//
// Usage: node tool/enterprise_audit/tests/sending_state_shots.cjs <current_base> <proposed_base> <files_dir> <out_dir>
const { chromium } = require('playwright');
const path = require('path');
const [CUR, NEW, FILES, OUT] = process.argv.slice(2);
const F = (n) => path.join(FILES, n);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const VPS = {
  mobile: { viewport: { width: 390, height: 844 }, isMobile: true, hasTouch: true, deviceScaleFactor: 2 },
  tablet: { viewport: { width: 768, height: 1024 }, isMobile: true, hasTouch: true, deviceScaleFactor: 1 },
  desktop: { viewport: { width: 1440, height: 900 }, deviceScaleFactor: 1 },
};
const stubInit = (cfg) => {
  window.__stubCfg = cfg;
  window.__MF_FIREBASE_STUB__ = {
    collection: (p) => ({ path: p }), doc: (p) => ({ path: p }),
    addDoc: () => new Promise((res, rej) => setTimeout(() => (window.__stubCfg.fail ? rej(new Error('simulated: write refused')) : res({ id: 'SIM' })), window.__stubCfg.delay)),
    setDoc: () => Promise.resolve(), getDoc: () => Promise.resolve({ exists: () => false }), serverTimestamp: () => 'ts',
  };
};
async function page(browser, vp, cfg) {
  const ctx = await browser.newContext({ ...VPS[vp], reducedMotion: 'reduce' });
  await ctx.route(/googletagmanager|google-analytics|gstatic|googleapis|api\.mavensflytravel/i, (r) => r.abort());
  await ctx.addInitScript(`(${stubInit.toString()})(${JSON.stringify(cfg)})`);
  return { ctx, p: await ctx.newPage() };
}
async function booking(p, base) {
  await p.goto(base + '/book/umrah-economy-15', { waitUntil: 'load' });
  await p.evaluate(() => { if (window.MF) window.MF.SEND_SLOW_MS = 1200; });
  await p.fill('#bkTravN', '2'); await p.fill('#bkWa', '0300 1234567');
  await p.locator('[data-next="1"]').click(); await sleep(120);
  await p.setInputFiles('#bkPhoto', F('ok-photo-120kb.jpg')); await p.setInputFiles('#bkPass', F('ok-passport-48kb.jpg')); await p.setInputFiles('#bkCnic', F('ok-cnic-300kb.jpg'));
  await p.locator('[data-next="2"]').click(); await sleep(120);
  await p.setInputFiles('#bkReceipt', F('ok-receipt-90kb.jpg')); await sleep(80);
  await p.locator('[data-next="3"]').scrollIntoViewIfNeeded();
  await p.locator('[data-next="3"]').click();
}
async function visa(p, base) {
  await p.goto(base + '/apply-visa/uae', { waitUntil: 'load' });
  await p.evaluate(() => { if (window.MF) window.MF.SEND_SLOW_MS = 1200; });
  await p.fill('#avWa', '0300 1234567');
  await p.locator('[data-avnext="1"]').click(); await sleep(120);
  await p.check('#avWaDocs');
  await p.locator('[data-avnext="2"]').click(); await sleep(120);
  await p.locator('[data-avnext="3"]').scrollIntoViewIfNeeded();
  await p.locator('[data-avnext="3"]').click();
}
// put whatever the customer is now meant to read at the top of the screen, below the sticky header
const frame = (p, sel) => p.evaluate((s) => {
  const el = [...document.querySelectorAll(s)].find((e) => getComputedStyle(e).display !== 'none' && e.getClientRects().length);
  if (el) window.scrollTo(0, Math.max(0, el.getBoundingClientRect().top + scrollY - 110));
}, sel);
(async () => {
  const b = await chromium.launch({ args: ['--no-sandbox'] });
  const shot = (p, id, side, vp) => p.screenshot({ path: path.join(OUT, `${id}--${side}-${vp}.jpg`), type: 'jpeg', quality: 84 }).then(() => console.log('ok', id, side, vp));
  try {
    // 1. The save has not finished (stalled connection). Today: "received" at once. Proposed: "Sending…", then the plain warning.
    for (const vp of ['mobile', 'tablet', 'desktop']) for (const [side, base] of [['current', CUR], ['proposed', NEW]]) {
      const { ctx, p } = await page(b, vp, { delay: 1e9, fail: false });
      await booking(p, base); await sleep(2200);
      await frame(p, '#bkDone .wstep');
      await sleep(250); await shot(p, 'a6-sending', side, vp); await ctx.close();
    }
    // 2. The save is refused. Today: back at the top of the form, message far below. Proposed: the reason beside the Submit button.
    for (const [side, base] of [['current', CUR], ['proposed', NEW]]) {
      const { ctx, p } = await page(b, 'mobile', { delay: 300, fail: true });
      await booking(p, base); await sleep(1200);
      await shot(p, 'a6-refused', side, 'mobile'); await ctx.close();
    }
    // 3. Visa application refused. Today: "Application received!" above a small "Could not submit". Proposed: back at the payment step.
    for (const [side, base] of [['current', CUR], ['proposed', NEW]]) {
      const { ctx, p } = await page(b, 'mobile', { delay: 300, fail: true });
      await visa(p, base); await sleep(1200);
      if (side === 'current') await frame(p, '#avWrap .ge-step[data-avstep="4"] h2');
      await sleep(250); await shot(p, 'a6-visa-refused', side, 'mobile'); await ctx.close();
    }
  } finally { await b.close(); }
})();
