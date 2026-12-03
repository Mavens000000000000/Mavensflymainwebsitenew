// Round 2 C6: test of the honest sending state on the trip planner (/plan), audit finding M-183.
// Saves are SIMULATED with the site's own test switch (window.__MF_FIREBASE_STUB__, mf-firebase.js):
// an in-memory fake, nothing leaves the browser. Run against a local copy only.
//
// Usage: node tool/enterprise_audit/design/round2/c6_planner_states.cjs <base_url> [shots_dir]
// Exit code 0 when every check passes.
const { chromium } = require('playwright');
const path = require('path');
const [BASE, SHOTS] = process.argv.slice(2);
if (!BASE || /mavensflytravel\.com/i.test(BASE)) { console.error('local base url needed'); process.exit(2); }
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// cfg: { delay: ms per write (1e9 = never), fail: reject every write }
const stubInit = (cfg) => {
  window.__writes = []; window.__stubCfg = cfg;
  window.__MF_FIREBASE_STUB__ = {
    collection: (p) => ({ path: p }), doc: (p) => ({ path: p }),
    addDoc: (ref, data) => new Promise((res, rej) => setTimeout(() => {
      if (window.__stubCfg.fail) return rej(new Error('simulated: write refused'));
      window.__writes.push({ path: ref.path, data: JSON.parse(JSON.stringify(data)) });
      res({ id: 'SIMDOC' + window.__writes.length });
    }, window.__stubCfg.delay)),
    setDoc: () => Promise.resolve(), getDoc: () => Promise.resolve({ exists: () => false }), serverTimestamp: () => 'ts',
  };
};

async function open(browser, cfg, slowMs, opts) {
  const ctx = await browser.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
  await ctx.route(/googletagmanager|google-analytics|gstatic|googleapis|api\.mavensflytravel|mavensflytravel\.com/i, (r) => r.abort());
  if (opts && opts.oldFirebase) {
    // a browser still holding a copy of mf-firebase.js from before the sending state existed
    await ctx.route(/\/assets\/js\/mf-firebase\.js/, async (route) => {
      const resp = await route.fetch(); let body = await resp.text();
      body += '\n;(function(){ if (window.MF) { delete window.MF.sendState; delete window.MF.writesPossible; } })();\n';
      await route.fulfill({ response: resp, body });
    });
  }
  if (cfg) await ctx.addInitScript(`(${stubInit.toString()})(${JSON.stringify(cfg)})`);
  const page = await ctx.newPage();
  const errors = [];
  page.on('pageerror', (e) => errors.push(String(e).slice(0, 160)));
  page.__errors = errors;
  await page.goto(BASE + '/plan', { waitUntil: 'load' });
  if (slowMs) await page.evaluate((ms) => { window.MF.SEND_SLOW_MS = ms; }, slowMs);
  return { ctx, page };
}

async function toLastStep(page) {
  await page.locator('#gpTypes button[data-v="Umrah"]').click();
  await page.locator('[data-gp-next="1"]').click();
  await page.locator('#gpMonths button').first().click(); await page.locator('#gpDurs button').first().click();
  await page.locator('[data-gp-next="2"]').click();
  await page.locator('#gpAdultsPlus').click();
  await page.locator('#gpOrigins button[data-v="Lahore"]').click();
  await page.locator('[data-gp-next="3"]').click();
  await page.locator('#gpBudgets button[data-v="Economy"]').click();
  await page.locator('[data-gp-next="4"]').click();
  await page.fill('#gpName', 'Ayesha Khan'); await page.fill('#gpWa', '0300 1234567'); await page.fill('#gpNotes', 'Travelling with elderly parents');
}
const send = async (page) => { await page.locator('[data-gp-next="5"]').click(); };

const snap = (page) => page.evaluate(() => {
  const vis = (e) => !!e && getComputedStyle(e).display !== 'none' && e.getClientRects().length > 0;
  const step = document.querySelector('#gpWizard .wstep[data-step="6"]');
  const h = step.querySelector('h2'), sub = step.querySelector('.sub'), note = step.querySelector('.mf-send-note');
  const wa = document.getElementById('gpWaLink'), noteWa = note ? note.querySelector('a') : null;
  const hr = h.getBoundingClientRect();
  return {
    lastStepShown: vis(step),
    heading: vis(h) ? h.textContent : null,
    headingInViewport: hr.top >= 0 && hr.bottom <= innerHeight,
    sub: vis(sub) ? sub.textContent.trim() : null,
    subIsError: !!sub && sub.classList.contains('mf-submit-err') && sub.getAttribute('role') === 'alert',
    sendingNote: note && vis(note) ? [...note.querySelectorAll('p')].filter(vis).map((p) => p.textContent.trim()) : null,
    noteRole: note ? note.getAttribute('role') : null,
    slowWa: noteWa && vis(noteWa) ? { label: noteWa.textContent, href: decodeURIComponent(noteWa.href) } : null,
    summaryShown: vis(document.getElementById('gpSummaryText')),
    summary: document.getElementById('gpSummaryText').textContent,
    waButtonShown: vis(wa), waLabel: wa.textContent.trim(), waHref: decodeURIComponent(wa.href),
    writes: (window.__writes || []).map((w) => w.path),
    doc: ((window.__writes || [])[0] || {}).data || null,
    leaveGuard: (() => { const e = new Event('beforeunload', { cancelable: true }); window.dispatchEvent(e); return e.defaultPrevented; })(),
    wide: document.documentElement.scrollWidth - document.documentElement.clientWidth,
  };
});

const RECEIVED = 'Plan received';
const RECEIVED_SUB = 'Our specialist is reading your brief now. If WhatsApp did not open automatically, tap below and your plan goes with the message.';
const SENDING = 'Sending your plan…';
const KEEP = 'Please keep this page open until it says “Plan received”.';
const SLOW = 'This is taking longer than usual. Your plan is not confirmed yet. Keep this page open, or send it to us on WhatsApp now.';
const FAIL_H = 'We could not send your plan';
const FAIL_SUB = 'Your plan is still on this page. Please send it to us on WhatsApp with the button below. Your plan goes with the message.';
const PLAN_LINE = 'Assalam o Alaikum! I just planned a trip on your website:';

(async () => {
  const browser = await chromium.launch({ args: ['--no-sandbox'] });
  const R = {}; const checks = [];
  const ok = (name, cond, got) => { checks.push({ name, pass: !!cond, got: cond ? undefined : got }); };
  const shot = async (page, name) => { if (SHOTS) await page.screenshot({ path: path.join(SHOTS, name + '.jpg'), type: 'jpeg', quality: 84 }); };
  try {
    // P1 no wiring (local and staging copies): exactly today's screen, nothing written
    { const { ctx, page } = await open(browser, null); await toLastStep(page); await send(page); await sleep(400);
      const s = R.dormant = await snap(page); await shot(page, 'c6-plan-dormant');
      ok('P1 dormant: heading is the page\'s own', s.heading === RECEIVED, s.heading);
      ok('P1 dormant: sentence is the page\'s own', s.sub === RECEIVED_SUB && !s.subIsError, s.sub);
      ok('P1 dormant: no sending note, no leave guard', s.sendingNote === null && s.leaveGuard === false, s);
      ok('P1 dormant: summary and WhatsApp button shown', s.summaryShown && s.waButtonShown, s);
      ok('P1 dormant: no script error', page.__errors.length === 0, page.__errors);
      await ctx.close(); }
    // P2 normal save, 1.2 s
    { const { ctx, page } = await open(browser, { delay: 1200, fail: false }); await toLastStep(page); await send(page); await sleep(350);
      const a = R.sending = await snap(page); await shot(page, 'c6-plan-sending');
      ok('P2 sending: heading says sending', a.heading === SENDING, a.heading);
      ok('P2 sending: heading is on screen', a.headingInViewport, a);
      ok('P2 sending: "Plan received" is not shown anywhere in the step', a.sub === null && !a.summaryShown && !a.waButtonShown, a);
      ok('P2 sending: keep-open note, announced politely', a.sendingNote && a.sendingNote.length === 1 && a.sendingNote[0] === KEEP && a.noteRole === 'status', a);
      ok('P2 sending: leaving the page asks first', a.leaveGuard === true, a.leaveGuard);
      ok('P2 sending: nothing written yet', a.writes.length === 0, a.writes);
      await sleep(1700);
      const b = R.saved = await snap(page); await shot(page, 'c6-plan-received');
      ok('P2 saved: heading is "Plan received"', b.heading === RECEIVED, b.heading);
      ok('P2 saved: the page\'s own sentence, not an error', b.sub === RECEIVED_SUB && !b.subIsError, b.sub);
      ok('P2 saved: summary and WhatsApp button back', b.summaryShown && b.waButtonShown && b.sendingNote === null, b);
      ok('P2 saved: leave guard removed', b.leaveGuard === false, b.leaveGuard);
      ok('P2 saved: exactly one record, in inquiries', b.writes.length === 1 && b.writes[0] === 'inquiries', b.writes);
      const d = b.doc || {};
      ok('P2 saved: record is what the planner saves today',
        d.source === 'trip-planner' && d.campaign === 'pakistan-market' && d.service === 'trip-planner' && d.name === 'Ayesha Khan' && d.phone === '0300 1234567' &&
        d.email === null && d.city === 'Lahore' && d.handled === false && d.dept === 'sales' && d.status === 'new' && d.paymentStatus === 'pending' && d.docsStatus === 'pending' &&
        d.packageId === null && d.packageTitle === null && typeof d.requestRef === 'string' && typeof d.createdAt === 'string' &&
        d.formAnswers && d.formAnswers.type === 'Umrah' && d.formAnswers.adults === 3 && d.formAnswers.children === 0 && d.formAnswers.origin === 'Lahore' &&
        d.formAnswers.budget === 'Economy' && d.formAnswers.notes === 'Travelling with elderly parents' && String(d.message).indexOf(PLAN_LINE) === 0, d);
      const keys = Object.keys(d).filter((k) => k !== 'attribution' && k !== 'campaignId').sort().join(',');
      ok('P2 saved: record has the same fields as today',
        keys === 'campaign,city,createdAt,dept,docsStatus,email,formAnswers,handled,message,name,packageId,packageTitle,paymentStatus,phone,requestRef,service,source,status', keys);
      ok('P2: no script error', page.__errors.length === 0, page.__errors);
      await ctx.close(); }
    // P3 the save never answers; slow threshold shortened to 1.5 s for the test
    { const { ctx, page } = await open(browser, { delay: 1e9, fail: false }, 1500); await toLastStep(page); await send(page); await sleep(600);
      const a = R.stall_early = await snap(page);
      ok('P3 stalled, early: still sending, no slow note yet', a.heading === SENDING && a.sendingNote.length === 1 && a.slowWa === null, a);
      await sleep(1600);
      const b = R.stall_slow = await snap(page); await shot(page, 'c6-plan-slow');
      ok('P3 stalled, later: says it is not confirmed yet', b.heading === SENDING && b.sendingNote.length === 3 && b.sendingNote[1] === SLOW, b.sendingNote);
      ok('P3 stalled, later: never says received', b.heading !== RECEIVED && b.sub === null, b);
      ok('P3 stalled, later: WhatsApp button carries the plan', b.slowWa && b.slowWa.label === 'Send on WhatsApp' && b.slowWa.href.indexOf('https://wa.me/923257359610?text=' + PLAN_LINE) === 0 && b.slowWa.href.indexOf('Name: Ayesha Khan') > 0, b.slowWa);
      ok('P3 stalled: leave guard still on, nothing wider than the screen', b.leaveGuard === true && b.wide <= 0, b);
      ok('P3: no script error', page.__errors.length === 0, page.__errors);
      await ctx.close(); }
    // P4 the save is refused
    { const { ctx, page } = await open(browser, { delay: 300, fail: true }); await toLastStep(page); await send(page); await sleep(150);
      const a = await snap(page);
      ok('P4 refused, before the answer: sending', a.heading === SENDING, a.heading);
      await sleep(900);
      const b = R.refused = await snap(page); await shot(page, 'c6-plan-not-sent');
      ok('P4 refused: heading says it was not sent', b.heading === FAIL_H, b.heading);
      ok('P4 refused: never says received or that a specialist is reading', b.heading !== RECEIVED && b.sub.indexOf('reading your brief') < 0, b.sub);
      ok('P4 refused: plain sentence, shown as an error and announced', b.sub === FAIL_SUB && b.subIsError, b);
      ok('P4 refused: heading on screen', b.headingInViewport, b);
      ok('P4 refused: the plan is still on the page', b.summaryShown && b.summary.indexOf(PLAN_LINE) === 0 && b.summary.indexOf('Notes: Travelling with elderly parents') > 0, b.summary);
      ok('P4 refused: WhatsApp button shown and carries the plan', b.waButtonShown && b.waHref.indexOf('https://wa.me/923257359610?text=' + PLAN_LINE) === 0, b.waHref);
      ok('P4 refused: nothing recorded, leave guard removed, sending note gone', b.writes.length === 0 && b.leaveGuard === false && b.sendingNote === null, b);
      ok('P4 refused: nothing wider than the screen', b.wide <= 0, b.wide);
      ok('P4: no script error', page.__errors.length === 0, page.__errors);
      await ctx.close(); }
    // P5 a browser holding an older mf-firebase.js (no MF.sendState): the plan is still sent, today's screen is kept
    { const { ctx, page } = await open(browser, { delay: 300, fail: false }, 0, { oldFirebase: true }); await toLastStep(page); await send(page); await sleep(900);
      const s = R.old_helper = await snap(page);
      ok('P5 older helper script: the plan is still saved once', s.writes.length === 1 && s.writes[0] === 'inquiries', s.writes);
      ok('P5 older helper script: today\'s screen, no error', s.heading === RECEIVED && s.sub === RECEIVED_SUB && page.__errors.length === 0, { h: s.heading, e: page.__errors });
      await ctx.close(); }
    // P6 a second tap cannot happen: the send button is on a step that is no longer shown
    { const { ctx, page } = await open(browser, { delay: 600, fail: false }); await toLastStep(page); await send(page); await sleep(100);
      const hidden = await page.evaluate(() => { const b = document.querySelector('[data-gp-next="5"]'); return b.getClientRects().length === 0; });
      await sleep(1200); const s = await snap(page);
      ok('P6 one record only: the send button is gone while sending', hidden && s.writes.length === 1, { hidden, writes: s.writes });
      await ctx.close(); }
  } finally { await browser.close(); }
  const failed = checks.filter((c) => !c.pass);
  for (const c of checks) console.log((c.pass ? 'PASS  ' : 'FAIL  ') + c.name + (c.pass ? '' : '\n        got: ' + JSON.stringify(c.got).slice(0, 600)));
  console.log(`\n${checks.length - failed.length} of ${checks.length} checks passed`);
  process.exit(failed.length ? 1 : 0);
})();
