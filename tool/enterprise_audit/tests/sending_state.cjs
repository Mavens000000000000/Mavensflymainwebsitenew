// Functional test for the honest "sending" state on the booking form and the visa application form.
// Saves are SIMULATED with the site's own test switch (window.__MF_FIREBASE_STUB__, mf-firebase.js):
// an in-memory fake, nothing leaves the browser. Run against a local copy only.
//
// Usage: node tool/enterprise_audit/tests/sending_state.cjs <base_url> <files_dir> [shots_dir]
const { chromium } = require('playwright');
const path = require('path');
const [BASE, FILES, SHOTS] = process.argv.slice(2);
const F = (n) => path.join(FILES, n);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// cfg: { delay: ms per write (1e9 = never), fail: reject every write }
const stubInit = (cfg) => {
  window.__writes = []; window.__stubCfg = cfg;
  window.__MF_FIREBASE_STUB__ = {
    collection: (p) => ({ path: p }), doc: (p) => ({ path: p }),
    addDoc: (ref, data) => new Promise((res, rej) => setTimeout(() => {
      if (window.__stubCfg.fail) return rej(new Error('simulated: write refused'));
      window.__writes.push({ path: ref.path, ref: data.requestRef || null, title: data.title || null });
      res({ id: 'SIMDOC' + window.__writes.length });
    }, window.__stubCfg.delay)),
    setDoc: () => Promise.resolve(), getDoc: () => Promise.resolve({ exists: () => false }), serverTimestamp: () => 'ts',
  };
};

async function open(browser, cfg, slowMs) {
  const ctx = await browser.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
  await ctx.route(/googletagmanager|google-analytics|gstatic|googleapis|api\.mavensflytravel/i, (r) => r.abort());
  if (cfg) await ctx.addInitScript(`(${stubInit.toString()})(${JSON.stringify(cfg)})`);
  const page = await ctx.newPage();
  const errors = [];
  page.on('pageerror', (e) => errors.push(String(e).slice(0, 160)));
  page.__errors = errors; page.__slow = slowMs;
  return { ctx, page };
}
const setSlow = (page) => page.evaluate((ms) => { if (ms && window.MF) window.MF.SEND_SLOW_MS = ms; }, page.__slow);

// ---- booking ----------------------------------------------------------------
async function bookingToSubmit(page, files) {
  await page.goto(BASE + '/book/umrah-economy-15', { waitUntil: 'load' });
  await setSlow(page);
  await page.fill('#bkTravN', '2'); await page.fill('#bkWa', '0300 1234567');
  await page.locator('[data-next="1"]').click(); await sleep(120);
  await page.setInputFiles('#bkPhoto', F(files.photo)); await page.setInputFiles('#bkPass', F(files.pass)); await page.setInputFiles('#bkCnic', F(files.cnic));
  await page.locator('[data-next="2"]').click(); await sleep(120);
  await page.setInputFiles('#bkReceipt', F(files.receipt)); await sleep(80);
  await page.locator('[data-next="3"]').scrollIntoViewIfNeeded();
}
const bookingSnap = (page) => page.evaluate(() => {
  const vis = (e) => !!e && getComputedStyle(e).display !== 'none' && e.getClientRects().length > 0;
  const done = document.getElementById('bkDone'), err = document.getElementById('mfSubmitErr'), note = document.querySelector('.mf-send-note');
  const r = err && vis(err) ? err.getBoundingClientRect() : null;
  return {
    doneShown: vis(done), formShown: vis(document.getElementById('bookWrap')),
    heading: done && vis(done) ? done.querySelector('h2').textContent : null,
    refVisible: vis(document.getElementById('bkRef')), ref: document.getElementById('bkRef').textContent,
    sendingNote: note && vis(note) ? [...note.querySelectorAll('p')].filter(vis).map((p) => p.textContent.trim()) : null,
    slowWa: note && vis(note.querySelector('a')) ? decodeURIComponent(note.querySelector('a').href).slice(0, 140) : null,
    error: r ? { text: err.innerText.replace(/\s+/g, ' ').trim(), inViewport: r.top >= 0 && r.bottom <= innerHeight, top: Math.round(r.top) } : null,
    docsNote: (document.getElementById('mfDocsNote') || {}).textContent || null,
    submitDisabled: document.querySelector('[data-next="3"]').disabled,
    typedPhoneKept: document.getElementById('bkWa').value,
    writes: (window.__writes || []).map((w) => w.path),
    writeRef: ((window.__writes || [])[0] || {}).ref || null,
    leaveGuard: (() => { const e = new Event('beforeunload', { cancelable: true }); window.dispatchEvent(e); return e.defaultPrevented; })(),
  };
});
const GOOD = { photo: 'ok-photo-120kb.jpg', pass: 'ok-passport-48kb.jpg', cnic: 'ok-cnic-300kb.jpg', receipt: 'ok-receipt-90kb.jpg' };

// ---- visa ----------------------------------------------------------------------
async function visaToSubmit(page, docFile) {
  await page.goto(BASE + '/apply-visa/uae', { waitUntil: 'load' });
  await setSlow(page);
  await page.fill('#avWa', '0300 1234567');
  await page.locator('[data-avnext="1"]').click(); await sleep(120);
  if (docFile) await page.setInputFiles('#avDoc0', F(docFile));
  await page.check('#avWaDocs');
  await page.locator('[data-avnext="2"]').click(); await sleep(120);
  await page.locator('[data-avnext="3"]').scrollIntoViewIfNeeded();
}
const visaSnap = (page) => page.evaluate(() => {
  const vis = (e) => !!e && getComputedStyle(e).display !== 'none' && e.getClientRects().length > 0;
  const step = (n) => document.querySelector('#avWrap .ge-step[data-avstep="' + n + '"]');
  const s4 = step(4), err = document.getElementById('mfSubmitErr'), note = document.querySelector('.mf-send-note');
  const r = err && vis(err) ? err.getBoundingClientRect() : null;
  return {
    stepShown: [1, 2, 3, 4].filter((n) => vis(step(n))),
    progressNow: [...document.querySelectorAll('#avProgress .st.now')].map((s) => s.getAttribute('data-s')),
    heading: vis(s4) ? s4.querySelector('h2').textContent : null,
    refVisible: vis(document.getElementById('avRef')), ref: document.getElementById('avRef').textContent,
    sendingNote: note && vis(note) ? [...note.querySelectorAll('p')].filter(vis).map((p) => p.textContent.trim()) : null,
    error: r ? { text: err.innerText.replace(/\s+/g, ' ').trim(), inViewport: r.top >= 0 && r.bottom <= innerHeight, top: Math.round(r.top) } : null,
    donePay: (document.getElementById('avDonePay') || {}).textContent || null,
    docsNote: (document.getElementById('mfDocsNote') || {}).textContent || null,
    typedPhoneKept: document.getElementById('avWa').value,
    writes: (window.__writes || []).map((w) => w.path), writeRef: ((window.__writes || [])[0] || {}).ref || null,
  };
});

(async () => {
  const browser = await chromium.launch({ args: ['--no-sandbox'] });
  const R = {};
  const shot = async (page, name) => { if (SHOTS) await page.screenshot({ path: path.join(SHOTS, name + '.jpg'), type: 'jpeg', quality: 84 }); };
  try {
    // B1 dormant copy (no test switch, no config): behaviour must be exactly as before
    { const { ctx, page } = await open(browser, null); await bookingToSubmit(page, GOOD);
      await page.locator('[data-next="3"]').click(); await sleep(400);
      R.booking_dormant = await bookingSnap(page); R.booking_dormant.errors = page.__errors; await shot(page, 'booking-dormant'); await ctx.close(); }
    // B2 normal save, 1.2 s per record
    { const { ctx, page } = await open(browser, { delay: 1200, fail: false }); await bookingToSubmit(page, GOOD);
      await page.locator('[data-next="3"]').click(); await sleep(350);
      R.booking_saving = await bookingSnap(page); await shot(page, 'booking-sending');
      await sleep(3200);
      R.booking_saved = await bookingSnap(page); R.booking_saved.errors = page.__errors; await shot(page, 'booking-received'); await ctx.close(); }
    // B3 save never finishes (stalled connection); slow threshold shortened to 1.5 s for the test
    { const { ctx, page } = await open(browser, { delay: 1e9, fail: false }, 1500); await bookingToSubmit(page, GOOD);
      await page.locator('[data-next="3"]').click(); await sleep(600);
      R.booking_stall_early = await bookingSnap(page);
      await sleep(1600);
      R.booking_stall_slow = await bookingSnap(page); R.booking_stall_slow.errors = page.__errors; await shot(page, 'booking-slow'); await ctx.close(); }
    // B4 save refused, then the customer tries again and it works
    { const { ctx, page } = await open(browser, { delay: 300, fail: true }); await bookingToSubmit(page, GOOD);
      await page.locator('[data-next="3"]').click(); await sleep(900);
      R.booking_refused = await bookingSnap(page); await shot(page, 'booking-failed');
      await page.evaluate(() => { window.__stubCfg.fail = false; });
      await page.locator('[data-next="3"]').click(); await sleep(1800);
      R.booking_retry_ok = await bookingSnap(page); R.booking_retry_ok.errors = page.__errors; await ctx.close(); }
    // B5 documents of the wrong kind, good receipt
    { const { ctx, page } = await open(browser, { delay: 200, fail: false });
      await bookingToSubmit(page, { photo: 'wrong-type-program.exe', pass: 'iphone-photo.heic', cnic: 'ok-cnic-300kb.jpg', receipt: 'ok-receipt-90kb.jpg' });
      await page.locator('[data-next="3"]').click(); await sleep(1500);
      R.booking_wrong_docs = await bookingSnap(page); await shot(page, 'booking-docs-not-attached'); await ctx.close(); }
    // B6 receipt of the wrong kind
    { const { ctx, page } = await open(browser, { delay: 200, fail: false });
      await bookingToSubmit(page, { ...GOOD, receipt: 'wrong-type-document.docx' });
      await page.locator('[data-next="3"]').click(); await sleep(900);
      R.booking_wrong_receipt = await bookingSnap(page); await ctx.close(); }

    // V1 dormant
    { const { ctx, page } = await open(browser, null); await visaToSubmit(page, null);
      await page.locator('[data-avnext="3"]').click(); await sleep(400);
      R.visa_dormant = await visaSnap(page); R.visa_dormant.errors = page.__errors; await ctx.close(); }
    // V2 normal save
    { const { ctx, page } = await open(browser, { delay: 1200, fail: false }); await visaToSubmit(page, 'ok-passport-48kb.jpg');
      await page.locator('[data-avnext="3"]').click(); await sleep(350);
      R.visa_saving = await visaSnap(page); await shot(page, 'visa-sending');
      await sleep(3600);
      R.visa_saved = await visaSnap(page); R.visa_saved.errors = page.__errors; await shot(page, 'visa-received'); await ctx.close(); }
    // V3 stalled
    { const { ctx, page } = await open(browser, { delay: 1e9, fail: false }, 1500); await visaToSubmit(page, null);
      await page.locator('[data-avnext="3"]').click(); await sleep(2200);
      R.visa_stall_slow = await visaSnap(page); await shot(page, 'visa-slow'); await ctx.close(); }
    // V4 refused, then retry
    { const { ctx, page } = await open(browser, { delay: 300, fail: true }); await visaToSubmit(page, null);
      await page.locator('[data-avnext="3"]').click(); await sleep(900);
      R.visa_refused = await visaSnap(page); await shot(page, 'visa-failed');
      await page.evaluate(() => { window.__stubCfg.fail = false; });
      await page.locator('[data-avnext="3"]').click(); await sleep(1500);
      R.visa_retry_ok = await visaSnap(page); R.visa_retry_ok.errors = page.__errors; await ctx.close(); }
    // V5 a document of the wrong kind
    { const { ctx, page } = await open(browser, { delay: 200, fail: false }); await visaToSubmit(page, 'wrong-type-document.docx');
      await page.locator('[data-avnext="3"]').click(); await sleep(1500);
      R.visa_wrong_doc = await visaSnap(page); await ctx.close(); }
  } finally { await browser.close(); }
  console.log(JSON.stringify(R, null, 1));
})();
