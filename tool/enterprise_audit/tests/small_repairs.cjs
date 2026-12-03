// Functional checks for three small repairs. Local copies only.
//  1. Destination guides: the "<Country> visa for Pakistanis" link goes to that country's page, and the page exists.
//  2. Old addresses: six that answered 'Page not found' now redirect.
//  3. Hotel, flight, group-ticket and transport forms accept numbers typed as +92..., 92... and overseas numbers.
//
// Usage: node tool/enterprise_audit/tests/small_repairs.cjs <base_url>
const { chromium } = require('playwright');
const BASE = process.argv[2];
const DEST = ['abu-dhabi', 'baku', 'bangkok', 'cairo', 'cappadocia', 'doha', 'dubai', 'istanbul', 'jeddah', 'kuala-lumpur', 'langkawi', 'london', 'madinah', 'makkah', 'paris', 'phuket', 'singapore', 'switzerland', 'taif'];
const OLD = ['/umrah-packagesdetails', '/donate-and-apply-umrah-for-free', '/visas/oman', '/visas/vietnam', '/visas/cambodia', '/visas/sri-lanka', '/visas/oman/'];
const STILL = ['/visas/uae', '/visas', '/umrah-packages', '/visas/saudi-arabia-umrah', '/mavensfly-umrah-packages', '/visas/not-a-country'];
const NUMBERS = ['0300 1234567', '0300-1234567', '03001234567', '+92 300 1234567', '923001234567', '0092 300 1234567', '+44 7700 900123', '12345', ''];
const FORMS = [['/hotels', 'gcHotelForm'], ['/flights', 'gcFlightForm'], ['/group-tickets', 'gcGroupForm'], ['/transport', 'gcTransportForm']];
(async () => {
  const browser = await chromium.launch({ args: ['--no-sandbox'] });
  const R = { base: BASE };
  try {
    const ctx = await browser.newContext({ viewport: { width: 390, height: 844 } });
    await ctx.route(/googletagmanager|google-analytics|gstatic|googleapis|api\.mavensflytravel|wa\.me|whatsapp/i, (r) => r.abort());
    const page = await ctx.newPage();
    const errors = []; page.on('pageerror', (e) => errors.push(String(e).slice(0, 160)));
    // 1
    R.visaLinks = [];
    for (const d of DEST) {
      await page.goto(BASE + '/destinations/' + d, { waitUntil: 'load' });
      const a = await page.evaluate(() => { const x = [...document.querySelectorAll('a')].find((e) => /visa for Pakistanis/.test(e.textContent)); return x ? { text: x.textContent.trim(), href: x.getAttribute('href') } : null; });
      const status = a ? (await page.request.get(BASE + a.href, { maxRedirects: 0 })).status() : null;
      R.visaLinks.push({ page: d, ...a, status });
    }
    // 2
    R.redirects = {};
    for (const u of OLD.concat(STILL)) { const r = await page.request.get(BASE + u, { maxRedirects: 0 }); R.redirects[u] = r.status() + (r.headers().location ? ' -> ' + r.headers().location : ''); }
    // 3
    R.phone = {};
    for (const [path, form] of FORMS) {
      R.phone[path] = {};
      for (const n of NUMBERS) {
        await page.goto(BASE + path, { waitUntil: 'load' });
        const res = await page.evaluate(({ form, n }) => {
          const f = document.getElementById(form); if (!f) return 'no form';
          // fill every required-looking field with something plausible, then the phone field with the number under test
          f.querySelectorAll('input,select,textarea').forEach((el) => {
            if (el.type === 'tel') return;
            if (el.tagName === 'SELECT') { if (el.options.length > 1 && !el.value) el.selectedIndex = 1; }
            else if (el.type === 'date') el.value = '2027-02-10';
            else if (el.type === 'number') el.value = el.value || '2';
            else if (el.type === 'text' || el.type === 'email' || el.tagName === 'TEXTAREA') el.value = el.value || (el.type === 'email' ? 'test@example.com' : 'Test');
          });
          const tel = f.querySelector('input[type="tel"]'); if (!tel) return 'no tel field';
          tel.value = n;
          const btn = f.querySelector('button[type="submit"],button:not([type]),input[type="submit"]');
          if (btn) btn.click(); else f.dispatchEvent(new Event('submit', { cancelable: true, bubbles: true }));
          const vis = (e) => !!e && getComputedStyle(e).display !== 'none' && e.getClientRects().length > 0;
          const errShown = [...f.querySelectorAll('.err,[id^="e"]')].filter((e) => vis(e) && e.textContent.trim()).map((e) => e.id || e.className);
          const waLink = [...document.querySelectorAll('a[id$="Wa"]')].find((a) => vis(a) && /wa\.me/.test(a.href || ''));
          return { accepted: !!waLink && errShown.length === 0, errShown };
        }, { form, n });
        R.phone[path][n || '(empty)'] = res && res.accepted !== undefined ? (res.accepted ? 'accepted' : 'refused ' + JSON.stringify(res.errShown)) : res;
      }
    }
    R.pageErrors = errors;
  } finally { await browser.close(); }
  console.log(JSON.stringify(R, null, 1));
})();
