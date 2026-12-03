// Fault injection for the "Sending…" state: if the new on-screen code breaks, the booking must still be
// saved and the confirmation must still appear. Saves are simulated (window.__MF_FIREBASE_STUB__).
// Usage: node tool/enterprise_audit/tests/sending_state_faults.cjs <base_url> <files_dir>
const { chromium } = require('playwright');
const path = require('path');
const [BASE, FILES] = process.argv.slice(2);
const F = (n) => path.join(FILES, n);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const stub = () => {
  window.__writes = [];
  window.__MF_FIREBASE_STUB__ = { collection: (p) => ({ path: p }), doc: (p) => ({ path: p }),
    addDoc: (ref) => new Promise((res) => setTimeout(() => { window.__writes.push(ref.path); res({ id: 'SIM' }); }, 300)),
    setDoc: () => Promise.resolve(), getDoc: () => Promise.resolve({ exists: () => false }), serverTimestamp: () => 'ts' };
};
// each fault breaks one thing the new code relies on, just before Submit is pressed
const FAULTS = {
  scrollIntoView_throws: () => { Element.prototype.scrollIntoView = function () { throw new Error('fault: scrollIntoView'); }; },
  insertBefore_throws_on_note: () => { const o = Node.prototype.insertBefore; Node.prototype.insertBefore = function (n, r) { if (n && n.className === 'mf-send-note') throw new Error('fault: insertBefore'); return o.call(this, n, r); }; },
  classList_add_throws: () => { const o = DOMTokenList.prototype.add; DOMTokenList.prototype.add = function (...a) { if (a.includes('mf-sending')) throw new Error('fault: classList.add'); return o.apply(this, a); }; },
  sendState_missing: () => { delete window.MF.sendState; window.MF.sendState = undefined; },
  all_new_helpers_missing: () => { ['sendState', 'writesPossible', 'submitError', 'clearSubmitError', 'docsNotAttached'].forEach((k) => { delete window.MF[k]; }); },
  sendState_throws: () => { window.MF.sendState = function () { throw new Error('fault: sendState'); }; },
  end_throws: () => { const o = window.MF.sendState; window.MF.sendState = function (a, b) { const st = o(a, b); return { end() { st.end(); throw new Error('fault: end'); } }; }; },
  docsNotAttached_throws_inside: () => { const o = Document.prototype.getElementById; Document.prototype.getElementById = function (id) { if (id === 'mfDocsNote') throw new Error('fault: getElementById'); return o.call(this, id); }; },
};
(async () => {
  const browser = await chromium.launch({ args: ['--no-sandbox'] });
  const R = {};
  try {
    for (const [name, fault] of Object.entries(FAULTS)) for (const form of ['booking', 'visa']) {
      const ctx = await browser.newContext({ viewport: { width: 390, height: 844 } });
      await ctx.route(/googletagmanager|google-analytics|gstatic|googleapis|api\.mavensflytravel/i, (r) => r.abort());
      await ctx.addInitScript(`(${stub.toString()})()`);
      const page = await ctx.newPage();
      const errs = []; page.on('pageerror', (e) => errs.push(String(e).slice(0, 90)));
      if (form === 'booking') {
        await page.goto(BASE + '/book/umrah-economy-15', { waitUntil: 'load' });
        await page.fill('#bkTravN', '2'); await page.fill('#bkWa', '0300 1234567');
        await page.locator('[data-next="1"]').click(); await sleep(100);
        await page.setInputFiles('#bkPhoto', F('ok-photo-120kb.jpg')); await page.setInputFiles('#bkPass', F('ok-passport-48kb.jpg')); await page.setInputFiles('#bkCnic', F('ok-cnic-300kb.jpg'));
        await page.locator('[data-next="2"]').click(); await sleep(100);
        await page.setInputFiles('#bkReceipt', F('ok-receipt-90kb.jpg')); await sleep(60);
        await page.evaluate(`(${fault.toString()})()`);
        await page.evaluate(() => document.querySelector('[data-next="3"]').click());
        await sleep(2200);
        R[name + ' / booking'] = await page.evaluate(() => ({ writes: window.__writes.length, heading: (document.querySelector('#bkDone h2') || {}).textContent, refShown: getComputedStyle(document.getElementById('bkRef')).display !== 'none' && document.getElementById('bkRef').getClientRects().length > 0, stuck: !!document.querySelector('.mf-sending, .mf-send-note'), formBack: getComputedStyle(document.getElementById('bookWrap')).display !== 'none' }));
      } else {
        await page.goto(BASE + '/apply-visa/uae', { waitUntil: 'load' });
        await page.fill('#avWa', '0300 1234567');
        await page.locator('[data-avnext="1"]').click(); await sleep(100);
        await page.setInputFiles('#avDoc0', F('ok-passport-48kb.jpg')); await page.check('#avWaDocs');
        await page.locator('[data-avnext="2"]').click(); await sleep(100);
        await page.evaluate(`(${fault.toString()})()`);
        await page.evaluate(() => document.querySelector('[data-avnext="3"]').click());
        await sleep(2200);
        R[name + ' / visa'] = await page.evaluate(() => { const s4 = document.querySelector('#avWrap .ge-step[data-avstep="4"]'); return { writes: window.__writes.length, heading: s4.querySelector('h2').textContent, step4: s4.style.display !== 'none', stuck: !!document.querySelector('.mf-sending, .mf-send-note') }; });
      }
      R[name + ' / ' + form].pageErrors = errs;
      await ctx.close();
    }
  } finally { await browser.close(); }
  let bad = 0;
  for (const [k, v] of Object.entries(R)) {
    const want = k.endsWith('booking') ? 4 : 3;
    const ok = v.writes === want && /received!/.test(v.heading || '') && !v.stuck && (k.endsWith('booking') ? v.refShown && !v.formBack : v.step4);
    if (!ok) bad++;
    console.log(ok ? 'OK  ' : 'FAIL', k.padEnd(44), JSON.stringify(v));
  }
  console.log('faults tested:', Object.keys(R).length, 'failures:', bad);
})();
