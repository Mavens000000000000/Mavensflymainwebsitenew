#!/usr/bin/env node
// Does every form field announce what it is for?
//
// Flutter derives a text field's accessible name from hintText — but only
// while the field is EMPTY. The name disappears as soon as anyone types,
// and a field that ships pre-filled never has one at all. DEPARTURE CITY
// on /umrah-packages ships pre-filled with "Lahore, Pakistan" and was a
// real 704x53 input with neither an aria-label nor a placeholder.
//
// Run:  node tool/audit/field-names.mjs [route ...]
import { browser, open, enableSemantics, scroll } from './lib.mjs';

const ROUTES = process.argv.slice(2).length
  ? process.argv.slice(2)
  : ['/contact', '/flights', '/umrah-packages', '/hotels', '/transport'];

const b = await browser();
let nameless = 0;
for (const route of ROUTES) {
  const { ctx, page } = await open(b, route);
  await enableSemantics(page);
  await scroll(page, 8, 600, 2000);
  const rows = await page.evaluate(() => [...document.querySelectorAll('input, textarea')].map((el) => ({
    // Flutter's own hidden editing element is not a user-facing control.
    internal: /flt-text-editing|transparentTextEditing/.test(el.className || ''),
    aria: (el.getAttribute('aria-label') || '').trim().slice(0, 44),
    ph: (el.getAttribute('placeholder') || '').trim().slice(0, 44),
  })));
  const real = rows.filter((r) => !r.internal);
  const bad = real.filter((r) => !r.aria && !r.ph);
  nameless += bad.length;
  console.log(`${route.padEnd(20)} ${real.length} field(s), ${bad.length} with no accessible name`);
  real.forEach((r) => console.log(`    ${r.aria || r.ph || '(NO NAME)'}`));
  await ctx.close();
}
await b.close();
process.exit(nameless ? 1 : 0);
