#!/usr/bin/env node
// Does the page actually stop when the visitor asks it to?
//
// Two frames, no interaction between them. Under prefers-reduced-motion
// they must be byte-identical; without it they should differ, or the
// probe is measuring nothing and would pass a page that never animated.
//
// Run:  node tool/audit/motion.mjs [route]
import { browser, open, scroll, hash } from './lib.mjs';

const route = process.argv[2] || '/';
const b = await browser();
const results = {};
for (const reduced of [true, false]) {
  const { ctx, page } = await open(b, route, { reduced });
  const probe = async (label, prepare) => {
    await prepare();
    const a = hash(await page.screenshot());
    await page.waitForTimeout(2500);
    const c = hash(await page.screenshot());
    (results[label] ||= {})[reduced ? 'reduced' : 'normal'] = a === c ? 'still' : 'moving';
  };
  await probe('idle at top', async () => {});
  await probe('mid page', () => scroll(page, 14, 700));
  await probe('after one more step', () => scroll(page, 1, 900));
  await ctx.close();
}
let bad = 0;
console.log('probe                    reduced    normal');
for (const [label, r] of Object.entries(results)) {
  const ok = r.reduced === 'still' && r.normal === 'moving';
  if (!ok) bad++;
  console.log(`${label.padEnd(24)} ${r.reduced.padEnd(10)} ${r.normal}${ok ? '' : '   <-- unexpected'}`);
}
await b.close();
if (bad) console.error('\nreduced must be still and normal must move; anything else means the probe or the gate is wrong');
process.exit(bad ? 1 : 0);
