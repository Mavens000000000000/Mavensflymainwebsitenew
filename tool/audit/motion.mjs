#!/usr/bin/env node
// Does the page hold still?
//
// It used to ask a different question — "does the page stop when the
// visitor ASKS it to" — and required `reduced` to be still while `normal`
// moved, on the reasoning that a probe which passes a page that never
// animated is measuring nothing.
//
// Ambient motion is now off for everybody (AppMotion.ambient, owner
// directive: "remove all animations from landing page and remove any
// lag"). So `normal` moving is no longer the healthy state — it is the
// regression. Both columns must read still.
//
// ── TWO THINGS THIS HAD TO STOP DOING ───────────────────────────────────
//
// It reached the lower page by scrolling, with lib.mjs's scroll(), and
// **that never moved this app**. Measured directly: after the page has
// fully settled, four wheel events at the pointer, four more with the
// pointer moved into the page, a synthetic WheelEvent dispatched on
// <flutter-view>, and four PageDown presses all leave the frame
// byte-identical. Pointer input itself works — hover and click drive the
// forms in the other probes — so this is specific to scrolling. The
// "mid page" and "after one more step" rows were therefore two more
// readings of the top of the page wearing different names, and the old
// probe's `normal: moving` came entirely from animation, never from
// having scrolled anywhere.
//
// The fix is to stop needing to scroll. A 1440x4200 viewport puts the
// hero, the destination marquee, the stats counters and the featured
// cards — every ambient animation the page had — in one frame, and a
// frame that does not move is a frame that does not move.
//
// And it could not prove itself. "Everything is still" is also what a
// blank page, a crashed engine, or a screenshot call that returns the
// same bytes twice would report. The control below mutates the DOM
// between two captures and requires the probe to notice; if it cannot see
// a red bar appear, its "still" means nothing and the run fails.
//
// Run:  node tool/audit/motion.mjs [route]
import { browser, open, hash } from './lib.mjs';

const route = process.argv[2] || '/';
const b = await browser();
const results = {};
let control = null;

for (const reduced of [true, false]) {
  const col = reduced ? 'reduced' : 'normal';
  for (const [label, size] of Object.entries({
    'above the fold': { width: 1440, height: 900 },
    'whole page': { width: 1440, height: 4200 },
    'phone, whole page': { width: 390, height: 3600 },
  })) {
    const { ctx, page } = await open(b, route, { ...size, reduced });
    const a = hash(await page.screenshot());
    await page.waitForTimeout(2500);
    const c = hash(await page.screenshot());
    (results[label] ||= {})[col] = a === c ? 'still' : 'moving';

    // Negative control, once: prove this capture path can see a change
    // at all. Anything that alters the pixels will do; a bar pinned over
    // the view is the least likely to be confused for site behaviour.
    if (control === null) {
      await page.evaluate(() => {
        const d = document.createElement('div');
        d.id = 'mf-control';
        d.style.cssText =
          'position:fixed;inset:0 0 auto 0;height:120px;background:#f00;z-index:2147483647';
        document.body.appendChild(d);
      });
      await page.waitForTimeout(600);
      const withBar = hash(await page.screenshot());
      control = withBar !== c;
      await page.evaluate(() => document.getElementById('mf-control')?.remove());
    }
    await ctx.close();
  }
}
await b.close();

console.log('probe                     reduced    normal');
let bad = 0;
for (const [label, r] of Object.entries(results)) {
  const ok = r.reduced === 'still' && r.normal === 'still';
  if (!ok) bad++;
  console.log(
    `${label.padEnd(25)} ${r.reduced.padEnd(10)} ${r.normal}` +
    `${ok ? '' : '   <-- still moving'}`);
}

console.log(`\nnegative control (an injected bar changes the frame): ${control ? 'ok' : 'FAILED'}`);
if (!control) {
  console.error('The probe cannot detect a changed frame, so every "still" above is meaningless.');
  process.exit(1);
}
if (bad) {
  console.error('\nAmbient motion is meant to be off site-wide; both columns must read still.');
  console.error('If motion was deliberately restored, flip AppMotion.ambient and update this file.');
  process.exit(1);
}
console.log('motion: the page holds still, with and without the OS preference');
