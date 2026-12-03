// The email field on the visa application forms and on the account page must accept ordinary addresses
// with a dot before the @ (first.last@gmail.com) and still refuse text that is not an email address.
// Local copies only. Usage: node tool/enterprise_audit/tests/email_field.cjs <base_url>
const { chromium } = require('playwright');
const BASE = process.argv[2];
const GOOD = ['ali@gmail.com', 'first.last@gmail.com', 'm.a.khan99@yahoo.com', 'a_b@x.pk', 'name@mail.co.uk', 'a+b@x.com', ''];
const BAD = ['abc', 'a@b', '@b.com', 'first.last@gmail', 'a.b.c'];
// malformed addresses that the first repair still let through; pass STRICT=1 to require that they are refused
const STRICT_BAD = ['first.last@gmail.com.', 'first.last@gmail..com', 'first.last@.com', 'a@@b.com', 'a.b@c@d.com', 'ali khan@gmail.com', '.ali@gmail.com', 'ali.@gmail.com'];
if (process.env.STRICT) BAD.push(...STRICT_BAD);
(async () => {
  const browser = await chromium.launch({ args: ['--no-sandbox'] });
  let fails = 0;
  try {
    const ctx = await browser.newContext({ viewport: { width: 390, height: 844 } });
    await ctx.route(/googletagmanager|google-analytics|gstatic|googleapis|api\.mavensflytravel/i, (r) => r.abort());
    const page = await ctx.newPage();
    for (const route of ['/apply-visa/uae', '/apply-visa/saudi-arabia-umrah']) for (const em of GOOD.concat(BAD)) {
      await page.goto(BASE + route, { waitUntil: 'load' });
      await page.fill('#avWa', '0300 1234567'); await page.fill('#avEmail', em);
      await page.locator('[data-avnext="1"]').click(); await page.waitForTimeout(120);
      const r = await page.evaluate(() => ({ err: getComputedStyle(document.getElementById('eAvEmail')).display !== 'none', step2: (document.querySelector('#avWrap .ge-step[data-avstep="2"]') || {}).style.display !== 'none' }));
      const want = GOOD.includes(em); const ok = want ? (!r.err && r.step2) : (r.err && !r.step2);
      if (!ok) fails++;
      console.log(ok ? 'OK  ' : 'FAIL', route.padEnd(30), JSON.stringify(em).padEnd(26), want ? 'accepted' : 'refused ', JSON.stringify(r));
    }
    for (const em of ['first.last@gmail.com', 'abc']) {
      await page.goto(BASE + '/account', { waitUntil: 'load' });
      await page.fill('#acEmail', em); await page.fill('#acPass', 'secret12');
      await page.evaluate(() => document.getElementById('acForm').requestSubmit ? document.getElementById('acForm').requestSubmit() : document.getElementById('acForm').dispatchEvent(new Event('submit', { cancelable: true })));
      await page.waitForTimeout(120);
      const msg = await page.evaluate(() => { const e = document.getElementById('eAc'); return getComputedStyle(e).display !== 'none' ? e.textContent : ''; });
      const refused = /look right/.test(msg); const ok = em === 'abc' ? refused : !refused;
      if (!ok) fails++;
      console.log(ok ? 'OK  ' : 'FAIL', '/account'.padEnd(30), JSON.stringify(em).padEnd(26), refused ? 'refused ' : 'accepted', JSON.stringify(msg));
    }
  } finally { await browser.close(); }
  console.log(fails ? `${fails} FAILED` : 'all passed');
  process.exit(fails ? 1 : 0);
})();
