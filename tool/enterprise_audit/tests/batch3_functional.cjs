// Functional checks for fix batch 3. Usage: node test_fn.cjs <base>
const { chromium } = require('playwright');
const BASE = process.argv[2];
const VISA = ['azerbaijan','cambodia','canada','china','egypt','indonesia','malaysia','oman','qatar','saudi-arabia-umrah','schengen','singapore','sri-lanka','thailand','turkey','uae','united-kingdom','united-states','vietnam'];
(async () => {
  const browser = await chromium.launch({ args: ['--no-sandbox'] });
  const out = { base: BASE };
  try {
    const ctx = await browser.newContext({ viewport: { width: 390, height: 844 }, permissions: ['clipboard-read', 'clipboard-write'] });
    await ctx.route(/googletagmanager|google-analytics|gstatic|googleapis|firebase/i, r => r.abort());
    const page = await ctx.newPage();
    const errors = []; page.on('pageerror', e => errors.push(String(e).slice(0, 200)));

    // ---- 1. Copy buttons on every visa application page that exists
    const res = await page.request.get(BASE + '/apply-visa/uae');
    const dirs = [];
    for (const v of VISA) { const r = await page.request.get(BASE + '/apply-visa/' + v); if (r.status() === 200) dirs.push(v); }
    out.visaPagesFound = dirs.length;
    let total = 0, worked = 0; const failures = [];
    for (const v of dirs) {
      await page.goto(BASE + '/apply-visa/' + v, { waitUntil: 'load' });
      const n = await page.locator('button.copy').count();
      for (let i = 0; i < n; i++) {
        total++;
        const r = await page.evaluate(async (i) => {
          const b = document.querySelectorAll('button.copy')[i];
          await navigator.clipboard.writeText('__sentinel__');
          const want = b.getAttribute('data-copy') || '';
          b.click();
          await new Promise(r => setTimeout(r, 60));
          const got = await navigator.clipboard.readText();
          return { want, got, text: b.textContent, cls: b.className };
        }, i);
        if (r.got === r.want && r.text === 'Copied' && /copied/.test(r.cls)) worked++; else if (failures.length < 3) failures.push({ page: v, i, ...r });
      }
    }
    out.copy = { buttons: total, worked, sampleFailures: failures };
    // the label must return to "Copy" after 2 s
    if (dirs.length) {
      await page.goto(BASE + '/apply-visa/' + dirs[0], { waitUntil: 'load' });
      out.copyLabelResets = await page.evaluate(async () => { const b = document.querySelector('button.copy'); const o = b.textContent; b.click(); await new Promise(r => setTimeout(r, 2300)); return { before: o, after: b.textContent, cls: b.className }; });
    }
    // the three pages that already worked must still work
    await page.goto(BASE + '/book/umrah-executive-10', { waitUntil: 'load' });
    out.copyBtnBookPage = await page.evaluate(async () => { const b = document.querySelector('.copy-btn'); if (!b) return 'no .copy-btn'; await navigator.clipboard.writeText('__s__'); b.click(); await new Promise(r => setTimeout(r, 60)); return { ok: (await navigator.clipboard.readText()) === b.getAttribute('data-copy'), text: b.textContent }; });

    // ---- 2. Package list on /umrah-packages
    await page.goto(BASE + '/umrah-packages', { waitUntil: 'load' });
    const pk = {};
    pk.onLoad = await page.evaluate(async () => {
      const live = document.getElementById('pkgList');
      const raw = await (await fetch(location.href)).text();
      const doc = new DOMParser().parseFromString(raw, 'text/html');
      const stat = doc.getElementById('pkgList');
      return { cards: live.children.length, bookNow: [...live.querySelectorAll('a')].filter(a => /Book now/.test(a.textContent)).map(a => a.getAttribute('href')),
        sameAsServedHtml: live.innerHTML === stat.innerHTML, count: document.getElementById('fCount').textContent };
    });
    await page.click('#priceChips .chip[data-price="lt300"]');
    pk.afterPriceFilter = await page.evaluate(() => { const l = document.getElementById('pkgList'); return { cards: l.children.length, names: [...l.querySelectorAll('h3')].map(h => h.textContent), bookNow: [...l.querySelectorAll('a')].filter(a => /Book now/.test(a.textContent)).length, count: document.getElementById('fCount').textContent }; });
    await page.click('#fClear');
    pk.afterClear = await page.evaluate(async () => {
      const live = document.getElementById('pkgList');
      const raw = await (await fetch(location.href)).text();
      const stat = new DOMParser().parseFromString(raw, 'text/html').getElementById('pkgList');
      let firstDiff = null;
      if (live.innerHTML !== stat.innerHTML) { const a = live.innerHTML, b = stat.innerHTML; let i = 0; while (i < a.length && a[i] === b[i]) i++; firstDiff = { at: i, live: a.slice(Math.max(0, i - 60), i + 100), served: b.slice(Math.max(0, i - 60), i + 100) }; }
      return { cards: live.children.length, bookNow: [...live.querySelectorAll('a')].filter(a => /Book now/.test(a.textContent)).map(a => a.getAttribute('href')), rebuiltEqualsServedHtml: live.innerHTML === stat.innerHTML, firstDiff, count: document.getElementById('fCount').textContent };
    });
    await page.selectOption('#sort', 'phi');
    pk.afterSortHigh = await page.evaluate(() => { const l = document.getElementById('pkgList'); return { first: l.querySelector('h3').textContent, bookNow: [...l.querySelectorAll('article')].map(a => /Book now/.test(a.textContent) ? a.querySelector('h3').textContent : null).filter(Boolean) }; });
    await page.fill('#q', 'zzzz');
    pk.noMatch = await page.evaluate(() => ({ cards: document.getElementById('pkgList').children.length, emptyShown: document.getElementById('pkgEmpty').classList.contains('show') }));
    out.packages = pk;
    // book-now target exists
    out.bookTargets = {};
    for (const id of ['umrah-economy-15', 'umrah-executive-10', 'umrah-vip-7']) out.bookTargets[id] = (await page.request.get(BASE + '/book/' + id)).status();

    // ---- 3. Booking form package list
    await page.goto(BASE + '/book/umrah-economy-15', { waitUntil: 'load' });
    const bk = {};
    bk.options = await page.evaluate(() => [...document.querySelectorAll('#bkPkg option')].map(o => o.value));
    const snap = () => page.evaluate(() => ({ path: location.pathname, selected: document.getElementById('bkPkg').value, text: (document.querySelector('.book-summary, #bkSummary, .summary') || document.body).innerText.replace(/\s+/g, ' ').slice(0, 0) }));
    const pageText = () => page.evaluate(() => document.body.innerText);
    const t0 = await pageText();
    await page.selectOption('#bkPkg', 'baku-tour');
    const t1 = await pageText();
    bk.afterTour = { ...(await snap()), mentionsBaku: /Baku Tour/.test(t1), mentionsPrice240: /240,000/.test(t1), textChanged: t0 !== t1 };
    bk.afterTourAddressStatus = (await page.request.get(BASE + (await page.evaluate(() => location.pathname)))).status();
    await page.selectOption('#bkPkg', 'umrah-vip-7');
    const t2 = await pageText();
    bk.afterVip = { ...(await snap()), mentionsVip: /VIP Umrah/.test(t2), mentionsPrice695: /695,000/.test(t2) };
    bk.afterVipAddressStatus = (await page.request.get(BASE + (await page.evaluate(() => location.pathname)))).status();
    await page.reload({ waitUntil: 'load' });
    bk.afterReload = { path: await page.evaluate(() => location.pathname), title: await page.title(), notFound: /Page not found/i.test(await pageText()) };
    out.booking = bk;
    out.pageErrors = errors;
  } finally { await browser.close(); }
  console.log(JSON.stringify(out, null, 1));
})();
