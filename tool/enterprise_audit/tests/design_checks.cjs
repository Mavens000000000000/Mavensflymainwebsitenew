// Checks of the built design that the first quality-control round found broken or untested.
// Local copies only. Every check prints PASS or FAIL with the measured numbers.
//
//  1. Phone menu: every link can be brought on screen and tapped, on short and sideways screens.
//  2. Footer: text keeps clear of the screen edge at every width; no lone column on tablets;
//     links are finger-sized on phones.
//  3. Home first screen: heading, price fact and both buttons are above the bottom bar,
//     the three facts stay inside the screen and the button labels stay on one line.
//  4. Top bar: 'Track my booking' and 'FAQ' can be reached above the footer at every width.
//  5. 'Install the app' can be opened on a desktop and from the phone menu.
//  6. Pages that were not redesigned keep their height (compared with the copy before the design).
//
// Usage: node tool/enterprise_audit/tests/design_checks.cjs <design_base> <before_base>
//   For the round-2 release (C1 to C7 and S1, approved 3 Dec), <before_base> is today's live site (origin/main
//   c00bbbf, e.g. the go-4 copy): check 6 then compares only pages that no approved proposal changes on purpose.
const { chromium } = require('playwright');
const [BASE, BEFORE] = process.argv.slice(2);
const BLOCK = /googletagmanager|google-analytics|gstatic|googleapis|api\.mavensflytravel|wa\.me|whatsapp/i;
let fails = 0;
const say = (ok, name, detail) => { if (!ok) fails++; console.log(`${ok ? 'PASS' : 'FAIL'}  ${name}${detail ? '  ' + detail : ''}`); };

(async () => {
  const browser = await chromium.launch({ args: ['--no-sandbox'] });
  const open = async (base, route, w, h, touch) => {
    const ctx = await browser.newContext({ viewport: { width: w, height: h }, hasTouch: !!touch, isMobile: !!touch, deviceScaleFactor: 1, reducedMotion: 'reduce' });
    await ctx.route((u) => BLOCK.test(u.href), (r) => r.abort());
    const page = await ctx.newPage();
    const errors = []; page.on('pageerror', (e) => errors.push(String(e).slice(0, 120)));
    await page.goto(base + route, { waitUntil: 'load' });
    await page.evaluate(() => document.fonts.ready);
    return { ctx, page, errors };
  };
  try {
    // 1. phone menu
    const SIZES = [[320, 568], [360, 560], [360, 640], [360, 668], [375, 553], [375, 635], [390, 664], [390, 844], [414, 640], [640, 360], [800, 360], [844, 390]];
    for (const route of ['/', '/visas/united-kingdom', '/contact']) {
      const bad = [];
      for (const [w, h] of SIZES) {
        for (const scrolled of [false, true]) {
          const { ctx, page } = await open(BASE, route, w, h, true);
          if (scrolled) await page.evaluate(() => window.scrollTo(0, 600));
          await page.click('#burger');
          const r = await page.evaluate(() => {
            const nav = document.getElementById('mobileNav');
            const links = [...nav.querySelectorAll('a')];
            const out = [];
            for (const a of links) {
              a.scrollIntoView({ block: 'nearest' });
              const b = a.getBoundingClientRect();
              const inside = b.top >= 0 && b.bottom <= window.innerHeight && b.left >= 0 && b.right <= window.innerWidth;
              const hit = document.elementFromPoint(b.left + b.width / 2, b.top + b.height / 2);
              if (!(inside && hit && (hit === a || a.contains(hit)))) out.push(a.textContent.trim());
            }
            const nb = nav.getBoundingClientRect();
            return { n: links.length, out, navBottom: Math.round(nb.bottom), vh: window.innerHeight, over: document.documentElement.scrollWidth - window.innerWidth };
          });
          if (r.out.length || r.navBottom > r.vh + 1 || r.over > 0) bad.push(`${w}x${h}${scrolled ? ' scrolled' : ''}: ${r.out.length} of ${r.n} unreachable, menu ends ${r.navBottom}/${r.vh}`);
          await ctx.close();
        }
      }
      say(!bad.length, `phone menu reachable on ${route} at ${SIZES.length} sizes, page top and scrolled`, bad.join(' | '));
    }
    // menu closes again and the page is usable
    {
      const { ctx, page, errors } = await open(BASE, '/', 360, 640, true);
      await page.click('#burger'); const o = await page.evaluate(() => document.getElementById('mobileNav').classList.contains('open'));
      await page.keyboard.press('Escape'); const c = await page.evaluate(() => document.getElementById('mobileNav').classList.contains('open'));
      say(o && !c && !errors.length, 'phone menu opens with the button and closes with Escape, no script error', JSON.stringify({ o, c, errors }));
      await ctx.close();
    }
    // 2. footer
    {
      const bad = [], rows = [];
      for (const w of [320, 360, 380, 381, 390, 414, 640, 641, 768, 900, 1020, 1021, 1024, 1159, 1160, 1280, 1440, 1920]) {
        const { ctx, page } = await open(BASE, '/', w, 900, w <= 900);
        const r = await page.evaluate(() => {
          const f = document.querySelector('footer .p-foot');
          const kids = [...f.children].map((k) => k.getBoundingClientRect());
          const texts = [...f.querySelectorAll('a,p,h4,img')].map((e) => e.getBoundingClientRect()).filter((b) => b.width > 0);
          const left = Math.min(...texts.map((b) => b.left)), right = Math.max(...texts.map((b) => b.right));
          const tops = [...new Set(kids.map((b) => Math.round(b.top)))];
          const perRow = tops.map((t) => kids.filter((b) => Math.round(b.top) === t).length);
          const lone = tops.map((t) => kids.filter((b) => Math.round(b.top) === t)).filter((row) => row.length === 1 && row[0].width < f.clientWidth * 0.6).length;
          const linkH = Math.min(...[...f.querySelectorAll('a')].map((a) => a.getBoundingClientRect().height));
          const bb = document.querySelector('.foot-bottom .container'); const bl = bb ? [...bb.children].map((e) => e.getBoundingClientRect().left) : [];
          return { left: Math.round(left), rightGap: Math.round(window.innerWidth - right), perRow, lone, linkH: Math.round(linkH), bottomLeft: bl.length ? Math.round(Math.min(...bl)) : null, over: document.documentElement.scrollWidth - window.innerWidth };
        });
        rows.push(`${w}:${r.perRow.join('+')}`);
        if (r.left < 16 || r.rightGap < 16 || (r.bottomLeft !== null && r.bottomLeft < 16) || r.over > 0) bad.push(`${w}px left ${r.left} right ${r.rightGap} bottom-line ${r.bottomLeft} overflow ${r.over}`);
        if (w > 640 && r.lone) bad.push(`${w}px lone column (${r.perRow.join('+')})`);
        if (w <= 640 && r.linkH < 44) bad.push(`${w}px link height ${r.linkH}`);
        await ctx.close();
      }
      say(!bad.length, 'footer keeps 16 px from both edges, no lone column above 640 px, links 44 px on phones', bad.join(' | ') || 'columns per row ' + rows.join(' '));
    }
    // 3. home first screen
    {
      const bad = [];
      for (const [w, h] of [[320, 520], [320, 550], [320, 568], [320, 621], [320, 640], [344, 600], [352, 640], [360, 512], [360, 530], [360, 560], [360, 621], [360, 640], [360, 668], [360, 800], [375, 553], [375, 621], [375, 667], [390, 512], [390, 600], [390, 621], [390, 664], [390, 844], [393, 621], [412, 780], [414, 896], [430, 932]]) {
        const { ctx, page } = await open(BASE, '/', w, h, true);
        const r = await page.evaluate(() => {
          const q = (s) => document.querySelector(s);
          const bar = q('.tabbar').getBoundingClientRect();
          const box = (e) => { const b = e.getBoundingClientRect(); return { t: Math.round(b.top), b: Math.round(b.bottom), l: Math.round(b.left), r: Math.round(b.right), h: Math.round(b.height) }; };
          const btns = [...document.querySelectorAll('.hero.p-hero .hero-cta .btn')].map(box);
          const facts = [...document.querySelectorAll('.p-facts li')].map(box);
          return { barTop: Math.round(bar.top), h1: box(q('.hero.p-hero h1')), btns, facts, vw: window.innerWidth, over: document.documentElement.scrollWidth - window.innerWidth };
        });
        const below = r.btns.filter((b) => b.b > r.barTop).length, wrapped = r.btns.filter((b) => b.h > 52).length;
        const factOut = r.facts.filter((f) => f.r > r.vw - 8 || f.l < 8).length, factBelow = r.facts.filter((f) => f.b > r.barTop).length;
        if (below || wrapped || factOut || factBelow || r.h1.t < 0 || r.over > 0) bad.push(`${w}x${h}: buttons below bar ${below} (end ${Math.max(...r.btns.map((b) => b.b))}, bar ${r.barTop}), label wrapped ${wrapped}, facts off edge ${factOut}, overflow ${r.over}`);
        await ctx.close();
      }
      say(!bad.length, 'home first screen: heading, facts and both buttons above the bottom bar at 26 phone sizes', bad.join(' | '));
    }
    // 3b. home first screen on laptops and tablets held sideways: both buttons inside the first screen
    {
      const bad = [];
      for (const [w, h] of [[1024, 600], [1024, 700], [1180, 720], [1280, 633], [1280, 720], [1366, 625], [1366, 657], [1366, 695], [1440, 780], [1536, 730], [1920, 940]]) {
        const { ctx, page } = await open(BASE, '/', w, h, false);
        const r = await page.evaluate(() => { const bt = [...document.querySelectorAll('.hero.p-hero .hero-cta .btn')].map((e) => Math.round(e.getBoundingClientRect().bottom)); const f = [...document.querySelectorAll('.p-facts li')].map((e) => Math.round(e.getBoundingClientRect().bottom)); return { btn: Math.max(...bt), facts: Math.max(...f), vh: window.innerHeight, h1: Math.round(document.querySelector('.hero.p-hero h1').getBoundingClientRect().top), over: document.documentElement.scrollWidth - window.innerWidth }; });
        if (r.btn > r.vh || r.over > 0 || r.h1 < 0) bad.push(`${w}x${h}: buttons end ${r.btn} of ${r.vh}`);
        await ctx.close();
      }
      say(!bad.length, 'home first screen: both buttons inside the first screen at 11 laptop and tablet window sizes', bad.join(' | '));
    }
    // 1b. a phone turned sideways that is wider than 900 px: the open phone menu must not stay over the page with no way to close it
    {
      const bad = [];
      for (const [w, h] of [[412, 915], [430, 932], [390, 844]]) {
        const { ctx, page } = await open(BASE, '/contact', w, h, true);
        await page.click('#burger');
        await page.setViewportSize({ width: h, height: w }); await page.waitForTimeout(150);
        const r = await page.evaluate(() => { const n = document.getElementById('mobileNav'), b = document.getElementById('burger'); const nv = n.getClientRects().length > 0, bv = b.getClientRects().length > 0; const nb = nv ? n.getBoundingClientRect() : null; return { menuShown: nv, buttonShown: bv, menuEnd: nb ? Math.round(nb.bottom) : 0, vh: window.innerHeight }; });
        // either the menu is gone, or the button to close it is there and the menu fits the screen
        if (r.menuShown && (!r.buttonShown || r.menuEnd > r.vh + 1)) bad.push(`${w}x${h} turned: ${JSON.stringify(r)}`);
        await page.setViewportSize({ width: w, height: h }); await page.waitForTimeout(150);
        const back = await page.evaluate(() => document.getElementById('burger').getClientRects().length > 0);
        if (!back) bad.push(`${w}x${h} turned back: no menu button`);
        await ctx.close();
      }
      say(!bad.length, 'phone turned sideways with the menu open: never left covering the page without a way to close it', bad.join(' | '));
    }
    // 4. top bar and header
    {
      const bad = [];
      for (const w of [641, 768, 900, 901, 920, 960, 1000, 1020, 1021, 1100, 1280, 1440]) {
        const { ctx, page } = await open(BASE, '/guides/makkah-hotel-distance-explained', w, 800, w <= 900);
        const r = await page.evaluate(() => {
          const vis = (e) => !!e && e.getClientRects().length > 0 && getComputedStyle(e).visibility !== 'hidden';
          const tb = document.querySelector('.topbar'); const items = [...tb.querySelectorAll('a,.reg')].filter(vis).map((e) => e.getBoundingClientRect()).sort((a, b) => a.left - b.left);
          let gap = 999; for (let i = 1; i < items.length; i++) gap = Math.min(gap, items[i].left - items[i - 1].right);
          const above = (href) => [...document.querySelectorAll(`.topbar a[href="${href}"], header.site nav.main a[href="${href}"]`)].some(vis) || vis(document.getElementById('burger'));
          const hd = document.querySelector('header.site'); const hk = [...hd.querySelectorAll('.logo, nav.main a, .header-cta, #burger')].filter(vis).map((e) => e.getBoundingClientRect()).sort((a, b) => a.left - b.left);
          let hgap = 999; for (let i = 1; i < hk.length; i++) hgap = Math.min(hgap, hk[i].left - hk[i - 1].right);
          return { tbH: Math.round(tb.getBoundingClientRect().height), n: items.length, gap: Math.round(gap), track: above('/track'), faq: above('/faqs'), hdH: Math.round(hd.querySelector('.container, .header-in, div').getBoundingClientRect().height), hgap: Math.round(hgap), lastRight: Math.round(Math.max(...items.map((b) => b.right))), over: document.documentElement.scrollWidth - window.innerWidth };
        });
        if (!r.track || !r.faq || r.tbH > 46 || r.gap < 10 || r.hgap < 8 || r.over > 0 || r.lastRight > w - 8) bad.push(`${w}px ${JSON.stringify(r)}`);
        await ctx.close();
      }
      say(!bad.length, 'top bar on one line with Track and FAQ reachable above the footer from 641 to 1440 px', bad.join(' | '));
    }
    // 5. install the app
    {
      const { ctx, page, errors } = await open(BASE, '/', 1440, 900, false);
      const n = await page.evaluate(() => [...document.querySelectorAll('[data-open-install]')].filter((e) => e.getClientRects().length > 0).length);
      await page.locator('footer [data-open-install]').first().click();
      const openD = await page.evaluate(() => document.getElementById('installSheet').classList.contains('open'));
      await ctx.close();
      const m = await open(BASE, '/', 360, 560, true);
      await m.page.click('#burger');
      await m.page.locator('#mobileNav [data-open-install]').scrollIntoViewIfNeeded();
      await m.page.locator('#mobileNav [data-open-install]').click();
      const openM = await m.page.evaluate(() => document.getElementById('installSheet').classList.contains('open'));
      await m.ctx.close();
      say(n >= 1 && openD && openM && !errors.length, "'Install the app' opens from the desktop footer and from the phone menu on a short screen", JSON.stringify({ visibleOnDesktop: n, openD, openM, errors }));
    }
    // 6. pages that were not redesigned keep their height
    // Until round 2 this list held ten pages: /about, /tours, /umrah-packages, /contact, /hajj-packages, /visas/uae,
    // /package/umrah-economy-15, /flights, /guides and /faqs. Every one of them is changed on purpose by a proposal
    // the owner approved on 3 Dec, so they left the list:
    //   C1 restyles every inner banner (167 pages, all ten above; on 92 the introduction moves below the banner);
    //   C2 rebuilds /umrah-packages; C7 rebuilds /package/umrah-economy-15 (and the other package pages);
    //   C4 sets text-heavy pages in a reading column at 1440 px (/about, /tours, /contact, /visas/uae, /flights,
    //   /guides, /faqs, /umrah-packages, /package/umrah-economy-15); C5 changes the price tables
    //   (/visas/uae, /flights on phones); C6 the /umrah-packages length row and the guides on phones and tablets;
    //   /hajj-packages also carries the Hajj note released on 3 Dec.
    // Measured on 3 Dec, all eight combined against today's live site: of 173 pages, only the home page keeps the
    // height of its content at 390, 768 and 1440 px (C3 changes only its bottom bar, S1 only its picture files).
    const SAME_HEIGHT = ['/'];
    if (BEFORE) {
      const bad = [];
      for (const route of SAME_HEIGHT) {
        for (const w of [390, 768, 1440]) {
          const hs = [];
          for (const base of [BEFORE, BASE]) {
            const { ctx, page } = await open(base, route, w, 900, w <= 900);
            hs.push(await page.evaluate(() => Math.round(document.querySelector('main').getBoundingClientRect().height)));
            await ctx.close();
          }
          if (hs[0] !== hs[1]) bad.push(`${route} at ${w}: ${hs[0]} -> ${hs[1]}`);
        }
      }
      say(!bad.length, `${SAME_HEIGHT.length === 1 ? 'the page' : SAME_HEIGHT.length + ' pages'} outside the redesign (${SAME_HEIGHT.join(', ')}) keep${SAME_HEIGHT.length === 1 ? 's' : ''} the height of its content at 390, 768 and 1440 px`, bad.join(' | '));
    }
  } finally { await browser.close(); }
  console.log(fails ? `\n${fails} check(s) FAILED` : '\nall checks passed');
  process.exit(fails ? 1 : 0);
})();
