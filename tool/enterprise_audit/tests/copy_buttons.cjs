// The 'Copy' buttons beside the bank details: the label must come back to 'Copy' after a double tap,
// and must say 'Copied' only when something really was copied. Local copies only.
// Usage: node tool/enterprise_audit/tests/copy_buttons.cjs <base_url>
const { chromium } = require('playwright');
const BASE = process.argv[2];
(async () => {
  const browser = await chromium.launch({ args: ['--no-sandbox'] });
  let fails = 0; const say = (ok, name, d) => { if (!ok) fails++; console.log(ok ? 'OK  ' : 'FAIL', name, d || ''); };
  try {
    for (const route of ['/apply-visa/uae', '/book/umrah-economy-15']) {
      const ctx = await browser.newContext({ viewport: { width: 390, height: 844 }, permissions: ['clipboard-read', 'clipboard-write'] });
      await ctx.route(/googletagmanager|google-analytics|gstatic|googleapis|api\.mavensflytravel/i, (r) => r.abort());
      const page = await ctx.newPage(); const errs = []; page.on('pageerror', (e) => errs.push(String(e).slice(0, 100)));
      await page.goto(BASE + route, { waitUntil: 'load' });
      const sel = '.copy-btn, button.copy';
      const n = await page.locator(sel).count();
      const first = () => page.evaluate((s) => { const b = document.querySelector(s); return { label: b.textContent.trim(), value: b.getAttribute('data-copy') }; }, sel);
      const before = await first();
      // 1. one tap: copied, then back
      await page.evaluate((s) => document.querySelector(s).click(), sel); await page.waitForTimeout(150);
      const mid = await first(); const clip = await page.evaluate(() => navigator.clipboard.readText());
      await page.waitForTimeout(2300); const after = await first();
      say(n > 0 && mid.label === 'Copied' && clip === before.value && after.label === before.label, `${route}: one tap copies the value and the label returns`, JSON.stringify({ n, before: before.label, mid: mid.label, after: after.label }));
      // 2. two taps within two seconds: the label still returns
      await page.evaluate((s) => document.querySelector(s).click(), sel); await page.waitForTimeout(400);
      await page.evaluate((s) => document.querySelector(s).click(), sel); await page.waitForTimeout(2600);
      const dbl = await first();
      say(dbl.label === before.label, `${route}: after a double tap the label returns to '${before.label}'`, JSON.stringify(dbl.label));
      // 3. the browser refuses both ways of copying: the button must not claim 'Copied'
      await page.evaluate(() => { navigator.clipboard.writeText = () => Promise.reject(new Error('refused')); document.execCommand = () => false; });
      await page.evaluate((s) => document.querySelector(s).click(), sel); await page.waitForTimeout(300);
      const refused = await first();
      say(refused.label !== 'Copied', `${route}: nothing copied, so the button does not say 'Copied'`, JSON.stringify(refused.label));
      // 4. the modern way is refused but the older way works: 'Copied'
      await page.evaluate(() => { document.execCommand = () => true; });
      await page.evaluate((s) => document.querySelector(s).click(), sel); await page.waitForTimeout(300);
      const older = await first();
      say(older.label === 'Copied', `${route}: the older way of copying still gives 'Copied'`, JSON.stringify(older.label));
      say(errs.length === 0, `${route}: no script error`, JSON.stringify(errs));
      await ctx.close();
    }
  } finally { await browser.close(); }
  console.log(fails ? `${fails} FAILED` : 'all passed'); process.exit(fails ? 1 : 0);
})();
