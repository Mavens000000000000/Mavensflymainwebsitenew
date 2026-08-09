#!/usr/bin/env node
// Can a keyboard user see where they are?
//
// Method: hold the page still with prefers-reduced-motion, then press Tab
// and diff the screenshot. On a still page, any pixel change IS the focus
// indicator. A stop that changes nothing is a stop the user cannot see.
//
// This found 11 blind stops on /umrah-packages, 8 on /plan, 7 on the
// homepage, and — because the count stopped rising — a forward-only
// keyboard trap in the Umrah wizard's autocomplete.
//
// Run:  node tool/audit/focus.mjs [route ...]
import { browser, open, enableSemantics, hash } from './lib.mjs';

const ROUTES = process.argv.slice(2).length
  ? process.argv.slice(2)
  : ['/', '/umrah-packages', '/plan', '/contact', '/hotels', '/flights', '/visas'];
const STOPS = Number(process.env.AUDIT_STOPS || 22);

const b = await browser();
let blindTotal = 0;
for (const route of ROUTES) {
  const { ctx, page } = await open(b, route);
  await enableSemantics(page);
  let prev = hash(await page.screenshot());
  const blind = [];
  for (let i = 1; i <= STOPS; i++) {
    await page.keyboard.press('Tab');
    await page.waitForTimeout(420);
    const cur = hash(await page.screenshot());
    if (cur === prev) {
      // Label is a hint only — see enableSemantics in lib.mjs.
      const hint = await page.evaluate(() => {
        const a = document.activeElement;
        if (!a) return '?';
        return (a.getAttribute('aria-label') || a.textContent || '').trim().split('\n').pop().slice(0, 30);
      });
      blind.push(`${i} (${hint})`);
    }
    prev = cur;
  }
  blindTotal += blind.length;
  console.log(`${route.padEnd(20)} ${blind.length}/${STOPS} stops with no visible focus` +
    (blind.length ? `\n    ${blind.join(', ')}` : ''));
  await ctx.close();
}
await b.close();
console.log(blindTotal ? `\n${blindTotal} blind stop(s)` : '\nevery tab stop draws something');
process.exit(blindTotal ? 1 : 0);
